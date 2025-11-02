import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as path;

import '../../ml/services/model_service.dart';
import '../../ml/models/threat_detection_result.dart';
import '../services/logging_service.dart';
import '../quarantine/quarantine_service.dart';
import '../platform/windows_pe_parser.dart';

/// Core scanner service for Sentinel Security Platform
///
/// Features:
/// - Real-time file system monitoring
/// - On-demand scanning with batch processing
/// - ML-based threat detection (TFLite)
/// - Isolate-based background processing
/// - Quarantine integration for detected threats
///
/// Performance targets:
/// - <100ms per file scanning
/// - 40+ files/second throughput
/// - 95%+ detection accuracy
/// - <0.1% false positive rate
class ScannerService {
  static final _logger = Logger('ScannerService');
  static bool _initialized = false;
  static bool _realtimeMonitoring = false;

  // Isolate management
  static final List<Isolate> _scannerIsolates = [];
  static final List<ReceivePort> _isolateReceivePorts = [];
  static final List<SendPort> _isolateSendPorts = [];

  // Scanning state
  static final StreamController<ScanResult> _scanResultController =
      StreamController<ScanResult>.broadcast();
  static final StreamController<ScanProgress> _scanProgressController =
      StreamController<ScanProgress>.broadcast();

  // File system monitoring
  static StreamSubscription<FileSystemEvent>? _fileWatcher;

  /// Initialize the scanner service
  static Future<void> initialize() async {
    if (_initialized) return;

    _logger.info('🔍 Initializing Scanner Service...');

    try {
      // Initialize scanner isolates for parallel processing
      await _initializeScannerIsolates();

      _initialized = true;
      _logger.info('✅ Scanner Service initialized');

    } catch (e, stackTrace) {
      _logger.severe('❌ Scanner Service initialization failed', e, stackTrace);
      rethrow;
    }
  }

  /// Initialize scanner isolates for parallel processing
  static Future<void> _initializeScannerIsolates() async {
    const int isolateCount = 4; // Optimal for most systems

    for (int i = 0; i < isolateCount; i++) {
      final receivePort = ReceivePort();
      _isolateReceivePorts.add(receivePort);
      final completer = Completer<SendPort>();

      final isolate = await Isolate.spawn(
        _scannerIsolateEntryPoint,
        receivePort.sendPort,
        debugName: 'ScannerIsolate-$i',
      );

      _scannerIsolates.add(isolate);

      // Listen for all messages from this isolate
      receivePort.listen((message) {
        if (message is SendPort && !completer.isCompleted) {
          // First message is the isolate's SendPort
          completer.complete(message);
        } else if (message is ScanResult) {
          _scanResultController.add(message);
        } else if (message is ScanProgress) {
          _scanProgressController.add(message);
        }
      });

      // Wait for isolate to send back its SendPort
      final sendPort = await completer.future;
      _isolateSendPorts.add(sendPort);

      _logger.info('✅ Scanner isolate $i initialized');
    }
  }

  /// Scanner isolate entry point
  static void _scannerIsolateEntryPoint(SendPort mainSendPort) {
    final receivePort = ReceivePort();
    mainSendPort.send(receivePort.sendPort);

    receivePort.listen((message) async {
      if (message is ScanRequest) {
        try {
          final result = await _performFileScan(message);
          mainSendPort.send(result);
        } catch (e) {
          mainSendPort.send(ScanResult.error(message.filePath, e.toString()));
        }
      }
    });
  }

  /// Perform actual file scanning (runs in isolate)
  static Future<ScanResult> _performFileScan(ScanRequest request) async {
    final stopwatch = Stopwatch()..start();

    try {
      // 1. Extract features from file
      final features = await _extractFileFeatures(request.filePath);

      // 2. Run ML inference
      final mlResult = await ModelService.predictThreat(features);

      // 3. Check YARA rules (if available)
      final yaraResults = await _checkYaraRules(request.filePath);

      // 4. Combine results and make decision
      final finalResult = _combineDetectionResults(
        request.filePath,
        mlResult,
        yaraResults,
      );

      stopwatch.stop();
      final scanTime = stopwatch.elapsedMilliseconds;

      // Log performance metrics
      LoggingService.getLogger('ScannerPerformance').info(
        '📊 Scan completed: ${path.basename(request.filePath)} | '
        'Time: ${scanTime}ms | '
        'Threat: ${finalResult.threatType} | '
        'Confidence: ${(finalResult.confidence * 100).toStringAsFixed(1)}%'
      );

      return finalResult;

    } catch (e) {
      stopwatch.stop();
      _logger.severe('❌ Scan failed for ${request.filePath}: $e');
      return ScanResult.error(request.filePath, e.toString());
    }
  }

  /// Extract features from file for ML model
  static Future<Map<String, dynamic>> _extractFileFeatures(String filePath) async {
    final file = File(filePath);
    final features = <String, dynamic>{};

    try {
      // File metadata features
      final stat = await file.stat();
      features['file_size'] = stat.size;
      features['file_modified'] = stat.modified.millisecondsSinceEpoch;

      // File extension and MIME type
      final extension = path.extension(filePath).toLowerCase();
      features['file_extension'] = extension;

      // PE header features (Windows executables)
      if (extension == '.exe' || extension == '.dll') {
        features.addAll(await _extractPEHeaderFeatures(filePath));
      }

      // Entropy and statistical features
      features.addAll(await _extractEntropyFeatures(filePath));

      // Behavioral heuristics
      features.addAll(await _extractBehavioralFeatures(filePath));

      return features;

    } catch (e) {
      _logger.warning('⚠️ Feature extraction failed for $filePath: $e');
      return {}; // Return empty features on error
    }
  }

  /// Extract PE header features for Windows executables
  static Future<Map<String, dynamic>> _extractPEHeaderFeatures(String filePath) async {
    try {
      // Use Windows platform channel for PE parsing
      final peFeatures = await WindowsPEParser.parsePEFile(filePath);

      // Convert PEFeatures to feature map for ML model
      final featureVector = peFeatures.toFeatureVector();

      // Return PE features as key-value map
      return {
        'pe_header_size': peFeatures.sizeOfOptionalHeader,
        'pe_sections_count': peFeatures.numberOfSections,
        'pe_imports_count': peFeatures.importedFunctions,
        'pe_exports_count': peFeatures.exportedFunctions,
        'pe_signature': peFeatures.peSignature,
        'pe_machine': peFeatures.machine,
        'pe_timestamp': peFeatures.timeDateStamp,
        'pe_characteristics': peFeatures.characteristics,
        'pe_subsystem': peFeatures.subsystem,
        'pe_entry_point': peFeatures.addressOfEntryPoint,
        'pe_image_base': peFeatures.imageBase,
        'pe_code_size': peFeatures.sizeOfCode,
        'pe_data_size': peFeatures.sizeOfInitializedData,
        'pe_import_table_size': peFeatures.importTableSize,
        'pe_export_table_size': peFeatures.exportTableSize,
        'pe_resource_table_size': peFeatures.resourceTableSize,
        'pe_security_table_size': peFeatures.securityTableSize,
        'pe_sections_executable': peFeatures.executableSections,
        'pe_sections_writable': peFeatures.writableSections,
        'pe_avg_section_entropy': peFeatures.avgSectionEntropy,
        'pe_max_section_entropy': peFeatures.maxSectionEntropy,
        'pe_imported_dlls': peFeatures.importedDLLs,
        'pe_kernel_imports': peFeatures.kernelImports,
        'pe_suspicious_imports': peFeatures.suspiciousImports,
        'pe_is_signed': peFeatures.isSigned ? 1 : 0,
        'pe_valid_signature': peFeatures.validSignature ? 1 : 0,
        'pe_packed_file': peFeatures.packedFile ? 1 : 0,
        'pe_overlay_present': peFeatures.overlayPresent ? 1 : 0,
        'pe_anomaly_score': peFeatures.peAnomalyScore,
        // Include full feature vector for ML model
        'pe_feature_vector': featureVector,
      };

    } catch (e) {
      _logger.warning('⚠️ PE header extraction failed for $filePath: $e');

      // Return empty features on failure
      return {
        'pe_header_size': 0,
        'pe_sections_count': 0,
        'pe_imports_count': 0,
        'pe_exports_count': 0,
        'pe_feature_vector': List.filled(156, 0.0), // Zero-filled vector
      };
    }
  }

  /// Extract entropy and statistical features
  static Future<Map<String, dynamic>> _extractEntropyFeatures(String filePath) async {
    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();

      // Calculate Shannon entropy
      final entropy = _calculateShannonEntropy(bytes);

      // Calculate byte frequency distribution
      final byteFreq = List<int>.filled(256, 0);
      for (final byte in bytes) {
        byteFreq[byte]++;
      }

      return {
        'entropy': entropy,
        'file_size_log': math.log(bytes.length + 1),
        'zero_byte_ratio': byteFreq[0] / bytes.length,
        'printable_ratio': _calculatePrintableRatio(bytes),
      };
    } catch (e) {
      return {
        'entropy': 0.0,
        'file_size_log': 0.0,
        'zero_byte_ratio': 0.0,
        'printable_ratio': 0.0,
      };
    }
  }

  /// Calculate Shannon entropy of byte sequence
  static double _calculateShannonEntropy(List<int> bytes) {
    final freq = List<int>.filled(256, 0);
    for (final byte in bytes) {
      freq[byte]++;
    }

    double entropy = 0.0;
    final length = bytes.length;

    for (final count in freq) {
      if (count > 0) {
        final probability = count / length;
        entropy -= probability * math.log(probability) / math.ln2;
      }
    }

    return entropy;
  }

  /// Calculate ratio of printable ASCII characters
  static double _calculatePrintableRatio(List<int> bytes) {
    int printableCount = 0;
    for (final byte in bytes) {
      if (byte >= 32 && byte <= 126) {
        printableCount++;
      }
    }
    return printableCount / bytes.length;
  }

  /// Extract behavioral heuristics features
  static Future<Map<String, dynamic>> _extractBehavioralFeatures(String filePath) async {
    final fileName = path.basename(filePath).toLowerCase();

    return {
      'suspicious_name': _checkSuspiciousFileName(fileName),
      'double_extension': _hasDoubleExtension(fileName),
      'hidden_file': fileName.startsWith('.'),
      'system_directory': _isInSystemDirectory(filePath),
      'temp_directory': _isInTempDirectory(filePath),
    };
  }

  /// Check for suspicious file names
  static bool _checkSuspiciousFileName(String fileName) {
    const suspiciousPatterns = [
      'svchost', 'csrss', 'winlogon', 'lsass', 'explorer',
      'trojan', 'virus', 'malware', 'crack', 'keygen',
    ];

    return suspiciousPatterns.any((pattern) => fileName.contains(pattern));
  }

  /// Check for double file extensions
  static bool _hasDoubleExtension(String fileName) {
    final parts = fileName.split('.');
    return parts.length > 2;
  }

  /// Check if file is in system directory
  static bool _isInSystemDirectory(String filePath) {
    final normalizedPath = filePath.toLowerCase();
    return normalizedPath.contains('system32') ||
           normalizedPath.contains('syswow64') ||
           normalizedPath.contains('windows');
  }

  /// Check if file is in temp directory
  static bool _isInTempDirectory(String filePath) {
    final normalizedPath = filePath.toLowerCase();
    return normalizedPath.contains('temp') ||
           normalizedPath.contains('tmp') ||
           normalizedPath.contains('appdata');
  }

  /// Check YARA rules (placeholder)
  static Future<List<String>> _checkYaraRules(String filePath) async {
    // TODO: Implement YARA rule checking
    // This will integrate with YARA library in future iteration
    return [];
  }

  /// Combine ML and YARA results into final decision
  static ScanResult _combineDetectionResults(
    String filePath,
    ThreatDetectionResult mlResult,
    List<String> yaraMatches,
  ) {
    // Combine ML confidence with YARA rule matches
    double finalConfidence = mlResult.confidence;
    String threatType = mlResult.threatType;

    // Boost confidence if YARA rules match
    if (yaraMatches.isNotEmpty) {
      finalConfidence = math.max(finalConfidence, 0.9);
      threatType = yaraMatches.first; // Use YARA rule name
    }

    // Determine threat level based on confidence
    ThreatLevel threatLevel;
    if (finalConfidence >= 0.9) {
      threatLevel = ThreatLevel.high;
    } else if (finalConfidence >= 0.7) {
      threatLevel = ThreatLevel.medium;
    } else if (finalConfidence >= 0.5) {
      threatLevel = ThreatLevel.low;
    } else {
      threatLevel = ThreatLevel.none;
    }

    return ScanResult(
      filePath: filePath,
      isThreat: finalConfidence >= 0.5, // Threshold for threat detection
      threatType: threatType,
      confidence: finalConfidence,
      threatLevel: threatLevel,
      yaraMatches: yaraMatches,
      scanTimestamp: DateTime.now(),
    );
  }

  /// Scan a single file
  static Future<ScanResult> scanFile(String filePath) async {
    if (!_initialized) {
      throw StateError('Scanner service not initialized');
    }

    _logger.info('🔍 Scanning file: ${path.basename(filePath)}');

    // Send scan request to available isolate
    final isolateIndex = _getAvailableIsolate();
    final request = ScanRequest(filePath);

    _isolateSendPorts[isolateIndex].send(request);

    // Wait for result
    await for (final result in _scanResultController.stream) {
      if (result.filePath == filePath) {
        // Handle threat detection
        if (result.isThreat) {
          await _handleThreatDetection(result);
        }

        return result;
      }
    }

    throw StateError('Scan result not received');
  }

  /// Get available scanner isolate (round-robin)
  static int _getAvailableIsolate() {
    // Simple round-robin selection
    // TODO: Implement proper load balancing
    return DateTime.now().millisecondsSinceEpoch % _isolateSendPorts.length;
  }

  /// Handle detected threat
  static Future<void> _handleThreatDetection(ScanResult result) async {
    LoggingService.logThreatDetection(
      result.filePath,
      result.threatType,
      result.confidence,
    );

    // Auto-quarantine high-confidence threats
    if (result.confidence >= 0.8) {
      try {
        await QuarantineService.quarantineFile(
          result.filePath,
          reason: 'Auto-quarantined: ${result.threatType} (${(result.confidence * 100).toStringAsFixed(1)}% confidence)',
        );

        _logger.warning('🔒 File auto-quarantined: ${path.basename(result.filePath)}');
      } catch (e) {
        _logger.severe('❌ Failed to quarantine threat: $e');
      }
    }
  }

  /// Start real-time file system monitoring
  static Future<void> startRealTimeMonitoring() async {
    if (_realtimeMonitoring) return;

    _logger.info('👁️ Starting real-time monitoring...');

    try {
      // Monitor Downloads folder (common threat entry point)
      final downloadsDir = Directory(path.join(
        Platform.environment['USERPROFILE'] ?? '',
        'Downloads',
      ));

      if (await downloadsDir.exists()) {
        _fileWatcher = downloadsDir.watch(recursive: true).listen((event) {
          if (event.type == FileSystemEvent.create) {
            _handleNewFile(event.path);
          }
        });
      }

      _realtimeMonitoring = true;
      _logger.info('✅ Real-time monitoring started');

    } catch (e) {
      _logger.severe('❌ Failed to start real-time monitoring: $e');
    }
  }

  /// Handle new file detected by file system watcher
  static void _handleNewFile(String filePath) async {
    // Skip temporary files and directories
    if (path.basename(filePath).startsWith('.') ||
        await FileSystemEntity.isDirectory(filePath)) {
      return;
    }

    _logger.info('📁 New file detected: ${path.basename(filePath)}');

    // Add small delay to ensure file is fully written
    await Future.delayed(const Duration(seconds: 1));

    try {
      await scanFile(filePath);
    } catch (e) {
      _logger.warning('⚠️ Failed to scan new file $filePath: $e');
    }
  }

  /// Stop real-time monitoring
  static Future<void> stopRealTimeMonitoring() async {
    if (!_realtimeMonitoring) return;

    _logger.info('🛑 Stopping real-time monitoring...');

    await _fileWatcher?.cancel();
    _fileWatcher = null;
    _realtimeMonitoring = false;

    _logger.info('✅ Real-time monitoring stopped');
  }

  /// Get scan results stream
  static Stream<ScanResult> get scanResults => _scanResultController.stream;

  /// Get scan progress stream
  static Stream<ScanProgress> get scanProgress => _scanProgressController.stream;

  /// Cleanup scanner service
  static Future<void> cleanup() async {
    _logger.info('🧹 Cleaning up Scanner Service...');

    await stopRealTimeMonitoring();

    // Kill all scanner isolates
    for (final isolate in _scannerIsolates) {
      isolate.kill();
    }

    // Close stream controllers
    await _scanResultController.close();
    await _scanProgressController.close();

    _scannerIsolates.clear();
    _isolateReceivePorts.clear();
    _isolateSendPorts.clear();

    _initialized = false;
    _logger.info('✅ Scanner Service cleanup complete');
  }
}

/// Scan request data structure
class ScanRequest {
  final String filePath;
  final DateTime timestamp;

  ScanRequest(this.filePath) : timestamp = DateTime.now();
}

/// Scan result data structure
class ScanResult {
  final String filePath;
  final bool isThreat;
  final String threatType;
  final double confidence;
  final ThreatLevel threatLevel;
  final List<String> yaraMatches;
  final DateTime scanTimestamp;
  final String? error;

  ScanResult({
    required this.filePath,
    required this.isThreat,
    required this.threatType,
    required this.confidence,
    required this.threatLevel,
    required this.yaraMatches,
    required this.scanTimestamp,
    this.error,
  });

  factory ScanResult.error(String filePath, String error) {
    return ScanResult(
      filePath: filePath,
      isThreat: false,
      threatType: 'Scan Error',
      confidence: 0.0,
      threatLevel: ThreatLevel.none,
      yaraMatches: [],
      scanTimestamp: DateTime.now(),
      error: error,
    );
  }

  bool get hasError => error != null;
}

/// Scan progress data structure
class ScanProgress {
  final int filesScanned;
  final int totalFiles;
  final String currentFile;
  final Duration elapsed;

  ScanProgress({
    required this.filesScanned,
    required this.totalFiles,
    required this.currentFile,
    required this.elapsed,
  });

  double get progress => totalFiles > 0 ? filesScanned / totalFiles : 0.0;
}

/// Threat level enumeration
enum ThreatLevel {
  none,
  low,
  medium,
  high,
}