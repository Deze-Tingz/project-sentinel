import 'dart:io';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

/// Centralized logging service for Sentinel
///
/// Features:
/// - Structured logging with levels
/// - File-based log persistence
/// - Console output for development
/// - Log rotation for production
/// - Privacy-safe logging (no sensitive data)
class LoggingService {
  static late File _logFile;
  static bool _initialized = false;

  /// Initialize the logging service
  static Future<void> initialize() async {
    if (_initialized) return;

    // Configure logging levels
    Logger.root.level = Level.INFO;

    // Setup log file
    await _setupLogFile();

    // Configure log output
    Logger.root.onRecord.listen((record) {
      final message = _formatLogMessage(record);

      // Always output to console in debug mode
      print(message);

      // Write to file
      _writeToFile(message);
    });

    _initialized = true;

    final logger = Logger('LoggingService');
    logger.info('📝 Logging service initialized');
    logger.info('📁 Log file: ${_logFile.path}');
  }

  /// Setup log file with rotation
  static Future<void> _setupLogFile() async {
    try {
      final appDir = await getApplicationSupportDirectory();
      final logsDir = Directory(path.join(appDir.path, 'logs'));

      // Create logs directory if it doesn't exist
      if (!await logsDir.exists()) {
        await logsDir.create(recursive: true);
      }

      // Create log file with timestamp
      final timestamp = DateTime.now().toIso8601String().split('T')[0];
      _logFile = File(path.join(logsDir.path, 'sentinel_$timestamp.log'));

      // Rotate old log files (keep last 7 days)
      await _rotateLogFiles(logsDir);

    } catch (e) {
      // Fallback to current directory if app directory is not available
      _logFile = File('sentinel_debug.log');
      print('⚠️ Using fallback log file: ${_logFile.path}');
    }
  }

  /// Rotate old log files to prevent disk space issues
  static Future<void> _rotateLogFiles(Directory logsDir) async {
    try {
      final files = await logsDir.list().toList();
      final logFiles = files
          .whereType<File>()
          .where((f) => path.basename(f.path).startsWith('sentinel_'))
          .toList();

      // Sort by modification time
      logFiles.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

      // Delete files older than 7 days
      final cutoffDate = DateTime.now().subtract(const Duration(days: 7));

      for (final file in logFiles) {
        if (file.lastModifiedSync().isBefore(cutoffDate)) {
          await file.delete();
        }
      }
    } catch (e) {
      print('⚠️ Failed to rotate log files: $e');
    }
  }

  /// Format log message with timestamp and structure
  static String _formatLogMessage(LogRecord record) {
    final timestamp = record.time.toIso8601String();
    final level = record.level.name.padRight(7);
    final logger = record.loggerName.padRight(20);

    String message = '[$timestamp] $level [$logger] ${record.message}';

    // Add error details if present
    if (record.error != null) {
      message += '\n  Error: ${record.error}';
    }

    // Add stack trace if present (truncated for readability)
    if (record.stackTrace != null) {
      final stackLines = record.stackTrace.toString().split('\n');
      final relevantLines = stackLines.take(5).join('\n  ');
      message += '\n  Stack: $relevantLines';
    }

    return message;
  }

  /// Write message to log file
  static void _writeToFile(String message) {
    try {
      _logFile.writeAsStringSync(
        '$message\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (e) {
      // Don't log this error to avoid infinite recursion
      print('⚠️ Failed to write to log file: $e');
    }
  }

  /// Get current log file path
  static String get logFilePath => _logFile.path;

  /// Create a named logger
  static Logger getLogger(String name) {
    return Logger(name);
  }

  /// Log security events with special formatting
  static void logSecurityEvent(String event, {Object? details}) {
    final logger = Logger('SecurityEvent');
    String message = '🛡️ SECURITY: $event';

    if (details != null) {
      // Sanitize details to avoid logging sensitive information
      final sanitized = _sanitizeForLogging(details.toString());
      message += ' | Details: $sanitized';
    }

    logger.warning(message);
  }

  /// Log threat detection events
  static void logThreatDetection(String filePath, String threatType, double confidence) {
    final logger = Logger('ThreatDetection');

    // Sanitize file path for privacy
    final sanitizedPath = _sanitizeFilePath(filePath);

    logger.warning(
      '🚨 THREAT DETECTED: $threatType | File: $sanitizedPath | Confidence: ${(confidence * 100).toStringAsFixed(1)}%'
    );
  }

  /// Sanitize data for logging (remove sensitive information)
  static String _sanitizeForLogging(String data) {
    // Remove potential sensitive patterns
    return data
        .replaceAll(RegExp(r'[A-Za-z0-9+/]{40,}'), '[HASH_REDACTED]') // Long base64/hashes
        .replaceAll(RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'), '[EMAIL_REDACTED]') // Emails
        .replaceAll(RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b'), '[IP_REDACTED]'); // IP addresses
  }

  /// Sanitize file paths for privacy
  static String _sanitizeFilePath(String filePath) {
    // Only show filename and immediate parent directory
    final pathParts = filePath.split(Platform.pathSeparator);
    if (pathParts.length > 2) {
      return '...${Platform.pathSeparator}${pathParts[pathParts.length - 2]}${Platform.pathSeparator}${pathParts.last}';
    }
    return filePath;
  }
}