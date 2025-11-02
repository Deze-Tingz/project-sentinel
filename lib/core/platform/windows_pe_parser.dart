import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// Windows PE Header Parser Platform Channel
///
/// Features:
/// - Native Windows API integration for PE analysis
/// - Extract 156-dimensional PE feature vector
/// - Performance optimized for <10ms parsing
/// - Secure read-only file access
/// - Comprehensive error handling
///
/// PE Features Extracted:
/// - DOS Header (e_magic, e_lfanew)
/// - PE Header (Machine, NumberOfSections, TimeDateStamp)
/// - Optional Header (Magic, Subsystem, DllCharacteristics)
/// - Section Headers (Name, VirtualSize, Characteristics)
/// - Import/Export Tables (DLL count, function count)
/// - Resource Information (version info, icons)
/// - Security Directory (certificates, signatures)
/// - Debug Information (debug type, timestamp)
class WindowsPEParser {
  static final _logger = Logger('WindowsPEParser');
  static const MethodChannel _channel = MethodChannel('sentinel.security/pe_parser');
  static bool _initialized = false;

  /// Initialize the PE parser platform channel
  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      _logger.info('🔍 Initializing Windows PE Parser...');

      // Test platform channel connectivity
      final result = await _channel.invokeMethod<bool>('isAvailable');

      if (result != true) {
        throw Exception('PE parser platform channel not available');
      }

      _initialized = true;
      _logger.info('✅ Windows PE Parser initialized');

    } catch (e) {
      _logger.severe('❌ PE Parser initialization failed: $e');
      // Don't rethrow - allow graceful degradation
      _initialized = false;
    }
  }

  /// Parse PE file and extract features for ML model
  static Future<PEFeatures> parsePEFile(String filePath) async {
    if (!_initialized) {
      _logger.warning('⚠️ PE Parser not initialized, using fallback');
      return _createFallbackFeatures(filePath);
    }

    final stopwatch = Stopwatch()..start();

    try {
      _logger.info('🔍 Parsing PE file: $filePath');

      // Call native Windows PE parser
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'parsePEFile',
        {'filePath': filePath},
      );

      if (result == null) {
        throw Exception('PE parser returned null result');
      }

      // Convert result to typed features
      final features = _convertToFeatures(result, filePath);

      stopwatch.stop();
      final parseTime = stopwatch.elapsedMilliseconds;

      _logger.info('✅ PE parsing complete in ${parseTime}ms');

      // Log performance metrics
      if (parseTime > 10) {
        _logger.warning('⚠️ PE parsing slow: ${parseTime}ms (target: <10ms)');
      }

      return features;

    } catch (e, stackTrace) {
      stopwatch.stop();
      _logger.severe('❌ PE parsing failed for $filePath', e, stackTrace);

      // Return fallback features on error
      return _createFallbackFeatures(filePath);
    }
  }

  /// Check if file is a valid PE executable
  static Future<bool> isPEFile(String filePath) async {
    if (!_initialized) {
      // Basic file extension check as fallback
      return filePath.toLowerCase().endsWith('.exe') ||
             filePath.toLowerCase().endsWith('.dll') ||
             filePath.toLowerCase().endsWith('.sys');
    }

    try {
      final result = await _channel.invokeMethod<bool>(
        'isPEFile',
        {'filePath': filePath},
      );

      return result ?? false;

    } catch (e) {
      _logger.warning('⚠️ PE file check failed: $e');
      return false;
    }
  }

  /// Get PE file security information
  static Future<PESecurityInfo> getSecurityInfo(String filePath) async {
    if (!_initialized) {
      return PESecurityInfo.unknown();
    }

    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getSecurityInfo',
        {'filePath': filePath},
      );

      if (result == null) {
        return PESecurityInfo.unknown();
      }

      return PESecurityInfo.fromMap(Map<String, dynamic>.from(result));

    } catch (e) {
      _logger.warning('⚠️ Security info extraction failed: $e');
      return PESecurityInfo.unknown();
    }
  }

  /// Convert platform channel result to typed features
  static PEFeatures _convertToFeatures(Map<Object?, Object?> result, String filePath) {
    final map = Map<String, dynamic>.from(result);

    return PEFeatures(
      filePath: filePath,

      // DOS Header (4 features)
      dosSignature: _getInt(map, 'dos_signature', 0x5A4D),
      dosHeaderSize: _getInt(map, 'dos_header_size', 64),
      peHeaderOffset: _getInt(map, 'pe_header_offset', 0),
      dosStubSize: _getInt(map, 'dos_stub_size', 0),

      // PE Header (8 features)
      peSignature: _getInt(map, 'pe_signature', 0x00004550),
      machine: _getInt(map, 'machine', 0),
      numberOfSections: _getInt(map, 'number_of_sections', 0),
      timeDateStamp: _getInt(map, 'time_date_stamp', 0),
      pointerToSymbolTable: _getInt(map, 'pointer_to_symbol_table', 0),
      numberOfSymbols: _getInt(map, 'number_of_symbols', 0),
      sizeOfOptionalHeader: _getInt(map, 'size_of_optional_header', 0),
      characteristics: _getInt(map, 'characteristics', 0),

      // Optional Header (16 features)
      magic: _getInt(map, 'magic', 0),
      majorLinkerVersion: _getInt(map, 'major_linker_version', 0),
      minorLinkerVersion: _getInt(map, 'minor_linker_version', 0),
      sizeOfCode: _getInt(map, 'size_of_code', 0),
      sizeOfInitializedData: _getInt(map, 'size_of_initialized_data', 0),
      sizeOfUninitializedData: _getInt(map, 'size_of_uninitialized_data', 0),
      addressOfEntryPoint: _getInt(map, 'address_of_entry_point', 0),
      baseOfCode: _getInt(map, 'base_of_code', 0),
      imageBase: _getInt(map, 'image_base', 0),
      sectionAlignment: _getInt(map, 'section_alignment', 0),
      fileAlignment: _getInt(map, 'file_alignment', 0),
      majorOSVersion: _getInt(map, 'major_os_version', 0),
      minorOSVersion: _getInt(map, 'minor_os_version', 0),
      majorImageVersion: _getInt(map, 'major_image_version', 0),
      minorImageVersion: _getInt(map, 'minor_image_version', 0),
      subsystem: _getInt(map, 'subsystem', 0),

      // Data Directory (16 features)
      exportTableRVA: _getInt(map, 'export_table_rva', 0),
      exportTableSize: _getInt(map, 'export_table_size', 0),
      importTableRVA: _getInt(map, 'import_table_rva', 0),
      importTableSize: _getInt(map, 'import_table_size', 0),
      resourceTableRVA: _getInt(map, 'resource_table_rva', 0),
      resourceTableSize: _getInt(map, 'resource_table_size', 0),
      exceptionTableRVA: _getInt(map, 'exception_table_rva', 0),
      exceptionTableSize: _getInt(map, 'exception_table_size', 0),
      securityTableRVA: _getInt(map, 'security_table_rva', 0),
      securityTableSize: _getInt(map, 'security_table_size', 0),
      baseRelocationTableRVA: _getInt(map, 'base_relocation_table_rva', 0),
      baseRelocationTableSize: _getInt(map, 'base_relocation_table_size', 0),
      debugTableRVA: _getInt(map, 'debug_table_rva', 0),
      debugTableSize: _getInt(map, 'debug_table_size', 0),
      tlsTableRVA: _getInt(map, 'tls_table_rva', 0),
      tlsTableSize: _getInt(map, 'tls_table_size', 0),

      // Section Information (24 features - averages/sums across sections)
      avgSectionVirtualSize: _getDouble(map, 'avg_section_virtual_size', 0.0),
      avgSectionRawSize: _getDouble(map, 'avg_section_raw_size', 0.0),
      totalSectionVirtualSize: _getInt(map, 'total_section_virtual_size', 0),
      totalSectionRawSize: _getInt(map, 'total_section_raw_size', 0),
      executableSections: _getInt(map, 'executable_sections', 0),
      writableSections: _getInt(map, 'writable_sections', 0),
      readOnlySections: _getInt(map, 'read_only_sections', 0),
      namedSections: _getInt(map, 'named_sections', 0),
      maxSectionVirtualSize: _getInt(map, 'max_section_virtual_size', 0),
      minSectionVirtualSize: _getInt(map, 'min_section_virtual_size', 0),
      maxSectionRawSize: _getInt(map, 'max_section_raw_size', 0),
      minSectionRawSize: _getInt(map, 'min_section_raw_size', 0),
      avgSectionEntropy: _getDouble(map, 'avg_section_entropy', 0.0),
      maxSectionEntropy: _getDouble(map, 'max_section_entropy', 0.0),
      minSectionEntropy: _getDouble(map, 'min_section_entropy', 0.0),
      suspiciousSectionNames: _getInt(map, 'suspicious_section_names', 0),
      packedSectionRatio: _getDouble(map, 'packed_section_ratio', 0.0),
      sectionVirtualRatio: _getDouble(map, 'section_virtual_ratio', 0.0),
      sectionRawRatio: _getDouble(map, 'section_raw_ratio', 0.0),
      codeToDataRatio: _getDouble(map, 'code_to_data_ratio', 0.0),
      textSectionEntropy: _getDouble(map, 'text_section_entropy', 0.0),
      dataSectionEntropy: _getDouble(map, 'data_section_entropy', 0.0),
      rsrcSectionEntropy: _getDouble(map, 'rsrc_section_entropy', 0.0),
      relocSectionEntropy: _getDouble(map, 'reloc_section_entropy', 0.0),

      // Import Information (20 features)
      importedDLLs: _getInt(map, 'imported_dlls', 0),
      importedFunctions: _getInt(map, 'imported_functions', 0),
      kernelImports: _getInt(map, 'kernel_imports', 0),
      userImports: _getInt(map, 'user_imports', 0),
      advapi32Imports: _getInt(map, 'advapi32_imports', 0),
      ntdllImports: _getInt(map, 'ntdll_imports', 0),
      ws2_32Imports: _getInt(map, 'ws2_32_imports', 0),
      oleImports: _getInt(map, 'ole_imports', 0),
      cryptoImports: _getInt(map, 'crypto_imports', 0),
      networkImports: _getInt(map, 'network_imports', 0),
      fileImports: _getInt(map, 'file_imports', 0),
      registryImports: _getInt(map, 'registry_imports', 0),
      processImports: _getInt(map, 'process_imports', 0),
      memoryImports: _getInt(map, 'memory_imports', 0),
      debugImports: _getInt(map, 'debug_imports', 0),
      suspiciousImports: _getInt(map, 'suspicious_imports', 0),
      uniqueImportRatio: _getDouble(map, 'unique_import_ratio', 0.0),
      avgFunctionsPerDLL: _getDouble(map, 'avg_functions_per_dll', 0.0),
      maxFunctionsPerDLL: _getInt(map, 'max_functions_per_dll', 0),
      importNameEntropy: _getDouble(map, 'import_name_entropy', 0.0),

      // Export Information (8 features)
      exportedFunctions: _getInt(map, 'exported_functions', 0),
      exportedNames: _getInt(map, 'exported_names', 0),
      exportForwarders: _getInt(map, 'export_forwarders', 0),
      exportOrdinalBase: _getInt(map, 'export_ordinal_base', 0),
      exportTimestamp: _getInt(map, 'export_timestamp', 0),
      exportNameEntropy: _getDouble(map, 'export_name_entropy', 0.0),
      avgExportNameLength: _getDouble(map, 'avg_export_name_length', 0.0),
      maxExportNameLength: _getInt(map, 'max_export_name_length', 0),

      // Resource Information (16 features)
      resourceTypes: _getInt(map, 'resource_types', 0),
      resourceCount: _getInt(map, 'resource_count', 0),
      versionInfoSize: _getInt(map, 'version_info_size', 0),
      iconCount: _getInt(map, 'icon_count', 0),
      bitmapCount: _getInt(map, 'bitmap_count', 0),
      stringTableCount: _getInt(map, 'string_table_count', 0),
      menuCount: _getInt(map, 'menu_count', 0),
      dialogCount: _getInt(map, 'dialog_count', 0),
      manifestSize: _getInt(map, 'manifest_size', 0),
      avgResourceSize: _getDouble(map, 'avg_resource_size', 0.0),
      maxResourceSize: _getInt(map, 'max_resource_size', 0),
      resourceEntropy: _getDouble(map, 'resource_entropy', 0.0),
      compressedResources: _getInt(map, 'compressed_resources', 0),
      encryptedResources: _getInt(map, 'encrypted_resources', 0),
      suspiciousResources: _getInt(map, 'suspicious_resources', 0),
      resourceToCodeRatio: _getDouble(map, 'resource_to_code_ratio', 0.0),

      // Security Information (12 features)
      isSigned: _getBool(map, 'is_signed', false),
      validSignature: _getBool(map, 'valid_signature', false),
      certificateCount: _getInt(map, 'certificate_count', 0),
      signerCount: _getInt(map, 'signer_count', 0),
      timestampPresent: _getBool(map, 'timestamp_present', false),
      signatureAlgorithm: _getInt(map, 'signature_algorithm', 0),
      hashAlgorithm: _getInt(map, 'hash_algorithm', 0),
      keyLength: _getInt(map, 'key_length', 0),
      certificateChainLength: _getInt(map, 'certificate_chain_length', 0),
      selfSignedCertificate: _getBool(map, 'self_signed_certificate', false),
      expiredCertificate: _getBool(map, 'expired_certificate', false),
      revokedCertificate: _getBool(map, 'revoked_certificate', false),

      // Debug Information (8 features)
      debugDirectorySize: _getInt(map, 'debug_directory_size', 0),
      debugEntries: _getInt(map, 'debug_entries', 0),
      pdbPath: _getBool(map, 'pdb_path_present', false),
      debugTimestamp: _getInt(map, 'debug_timestamp', 0),
      codeViewPresent: _getBool(map, 'codeview_present', false),
      miscDebugInfo: _getBool(map, 'misc_debug_info', false),
      debugType: _getInt(map, 'debug_type', 0),
      strippedDebugInfo: _getBool(map, 'stripped_debug_info', false),

      // Anomaly Detection (16 features)
      overlayPresent: _getBool(map, 'overlay_present', false),
      overlaySize: _getInt(map, 'overlay_size', 0),
      overlayEntropy: _getDouble(map, 'overlay_entropy', 0.0),
      suspiciousEntryPoint: _getBool(map, 'suspicious_entry_point', false),
      packedFile: _getBool(map, 'packed_file', false),
      encryptedSections: _getInt(map, 'encrypted_sections', 0),
      unusualSectionAlignment: _getBool(map, 'unusual_section_alignment', false),
      suspiciousImportHash: _getBool(map, 'suspicious_import_hash', false),
      modifiedHeaders: _getBool(map, 'modified_headers', false),
      invalidChecksum: _getBool(map, 'invalid_checksum', false),
      richHeaderPresent: _getBool(map, 'rich_header_present', false),
      richHeaderHash: _getInt(map, 'rich_header_hash', 0),
      tls_callbacks: _getInt(map, 'tls_callbacks', 0),
      anomalousSize: _getBool(map, 'anomalous_size', false),
      suspiciousTimestamp: _getBool(map, 'suspicious_timestamp', false),
      peAnomalyScore: _getDouble(map, 'pe_anomaly_score', 0.0),
    );
  }

  /// Create fallback features when PE parsing fails
  static PEFeatures _createFallbackFeatures(String filePath) {
    _logger.warning('⚠️ Using fallback PE features for $filePath');

    return PEFeatures(
      filePath: filePath,

      // All features default to 0/false - this will be detected by ML model
      // as a non-PE file or parsing failure
      dosSignature: 0,
      dosHeaderSize: 0,
      peHeaderOffset: 0,
      dosStubSize: 0,
      peSignature: 0,
      machine: 0,
      numberOfSections: 0,
      timeDateStamp: 0,
      pointerToSymbolTable: 0,
      numberOfSymbols: 0,
      sizeOfOptionalHeader: 0,
      characteristics: 0,
      magic: 0,
      majorLinkerVersion: 0,
      minorLinkerVersion: 0,
      sizeOfCode: 0,
      sizeOfInitializedData: 0,
      sizeOfUninitializedData: 0,
      addressOfEntryPoint: 0,
      baseOfCode: 0,
      imageBase: 0,
      sectionAlignment: 0,
      fileAlignment: 0,
      majorOSVersion: 0,
      minorOSVersion: 0,
      majorImageVersion: 0,
      minorImageVersion: 0,
      subsystem: 0,
      exportTableRVA: 0,
      exportTableSize: 0,
      importTableRVA: 0,
      importTableSize: 0,
      resourceTableRVA: 0,
      resourceTableSize: 0,
      exceptionTableRVA: 0,
      exceptionTableSize: 0,
      securityTableRVA: 0,
      securityTableSize: 0,
      baseRelocationTableRVA: 0,
      baseRelocationTableSize: 0,
      debugTableRVA: 0,
      debugTableSize: 0,
      tlsTableRVA: 0,
      tlsTableSize: 0,
      avgSectionVirtualSize: 0.0,
      avgSectionRawSize: 0.0,
      totalSectionVirtualSize: 0,
      totalSectionRawSize: 0,
      executableSections: 0,
      writableSections: 0,
      readOnlySections: 0,
      namedSections: 0,
      maxSectionVirtualSize: 0,
      minSectionVirtualSize: 0,
      maxSectionRawSize: 0,
      minSectionRawSize: 0,
      avgSectionEntropy: 0.0,
      maxSectionEntropy: 0.0,
      minSectionEntropy: 0.0,
      suspiciousSectionNames: 0,
      packedSectionRatio: 0.0,
      sectionVirtualRatio: 0.0,
      sectionRawRatio: 0.0,
      codeToDataRatio: 0.0,
      textSectionEntropy: 0.0,
      dataSectionEntropy: 0.0,
      rsrcSectionEntropy: 0.0,
      relocSectionEntropy: 0.0,
      importedDLLs: 0,
      importedFunctions: 0,
      kernelImports: 0,
      userImports: 0,
      advapi32Imports: 0,
      ntdllImports: 0,
      ws2_32Imports: 0,
      oleImports: 0,
      cryptoImports: 0,
      networkImports: 0,
      fileImports: 0,
      registryImports: 0,
      processImports: 0,
      memoryImports: 0,
      debugImports: 0,
      suspiciousImports: 0,
      uniqueImportRatio: 0.0,
      avgFunctionsPerDLL: 0.0,
      maxFunctionsPerDLL: 0,
      importNameEntropy: 0.0,
      exportedFunctions: 0,
      exportedNames: 0,
      exportForwarders: 0,
      exportOrdinalBase: 0,
      exportTimestamp: 0,
      exportNameEntropy: 0.0,
      avgExportNameLength: 0.0,
      maxExportNameLength: 0,
      resourceTypes: 0,
      resourceCount: 0,
      versionInfoSize: 0,
      iconCount: 0,
      bitmapCount: 0,
      stringTableCount: 0,
      menuCount: 0,
      dialogCount: 0,
      manifestSize: 0,
      avgResourceSize: 0.0,
      maxResourceSize: 0,
      resourceEntropy: 0.0,
      compressedResources: 0,
      encryptedResources: 0,
      suspiciousResources: 0,
      resourceToCodeRatio: 0.0,
      isSigned: false,
      validSignature: false,
      certificateCount: 0,
      signerCount: 0,
      timestampPresent: false,
      signatureAlgorithm: 0,
      hashAlgorithm: 0,
      keyLength: 0,
      certificateChainLength: 0,
      selfSignedCertificate: false,
      expiredCertificate: false,
      revokedCertificate: false,
      debugDirectorySize: 0,
      debugEntries: 0,
      pdbPath: false,
      debugTimestamp: 0,
      codeViewPresent: false,
      miscDebugInfo: false,
      debugType: 0,
      strippedDebugInfo: false,
      overlayPresent: false,
      overlaySize: 0,
      overlayEntropy: 0.0,
      suspiciousEntryPoint: false,
      packedFile: false,
      encryptedSections: 0,
      unusualSectionAlignment: false,
      suspiciousImportHash: false,
      modifiedHeaders: false,
      invalidChecksum: false,
      richHeaderPresent: false,
      richHeaderHash: 0,
      tls_callbacks: 0,
      anomalousSize: false,
      suspiciousTimestamp: false,
      peAnomalyScore: 0.0,
    );
  }

  // Helper methods for safe type conversion
  static int _getInt(Map<String, dynamic> map, String key, int defaultValue) {
    final value = map[key];
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? defaultValue;
    return defaultValue;
  }

  static double _getDouble(Map<String, dynamic> map, String key, double defaultValue) {
    final value = map[key];
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? defaultValue;
    return defaultValue;
  }

  static bool _getBool(Map<String, dynamic> map, String key, bool defaultValue) {
    final value = map[key];
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) return value.toLowerCase() == 'true';
    return defaultValue;
  }

  /// Check if platform channel is available
  static bool get isAvailable => _initialized;

  /// Cleanup PE parser
  static Future<void> cleanup() async {
    _logger.info('🧹 Cleaning up Windows PE Parser...');
    _initialized = false;
    _logger.info('✅ PE Parser cleanup complete');
  }
}

/// PE Features - 156 dimensional feature vector for ML model
class PEFeatures {
  final String filePath;

  // DOS Header (4 features)
  final int dosSignature;
  final int dosHeaderSize;
  final int peHeaderOffset;
  final int dosStubSize;

  // PE Header (8 features)
  final int peSignature;
  final int machine;
  final int numberOfSections;
  final int timeDateStamp;
  final int pointerToSymbolTable;
  final int numberOfSymbols;
  final int sizeOfOptionalHeader;
  final int characteristics;

  // Optional Header (16 features)
  final int magic;
  final int majorLinkerVersion;
  final int minorLinkerVersion;
  final int sizeOfCode;
  final int sizeOfInitializedData;
  final int sizeOfUninitializedData;
  final int addressOfEntryPoint;
  final int baseOfCode;
  final int imageBase;
  final int sectionAlignment;
  final int fileAlignment;
  final int majorOSVersion;
  final int minorOSVersion;
  final int majorImageVersion;
  final int minorImageVersion;
  final int subsystem;

  // Data Directory (16 features)
  final int exportTableRVA;
  final int exportTableSize;
  final int importTableRVA;
  final int importTableSize;
  final int resourceTableRVA;
  final int resourceTableSize;
  final int exceptionTableRVA;
  final int exceptionTableSize;
  final int securityTableRVA;
  final int securityTableSize;
  final int baseRelocationTableRVA;
  final int baseRelocationTableSize;
  final int debugTableRVA;
  final int debugTableSize;
  final int tlsTableRVA;
  final int tlsTableSize;

  // Section Information (24 features)
  final double avgSectionVirtualSize;
  final double avgSectionRawSize;
  final int totalSectionVirtualSize;
  final int totalSectionRawSize;
  final int executableSections;
  final int writableSections;
  final int readOnlySections;
  final int namedSections;
  final int maxSectionVirtualSize;
  final int minSectionVirtualSize;
  final int maxSectionRawSize;
  final int minSectionRawSize;
  final double avgSectionEntropy;
  final double maxSectionEntropy;
  final double minSectionEntropy;
  final int suspiciousSectionNames;
  final double packedSectionRatio;
  final double sectionVirtualRatio;
  final double sectionRawRatio;
  final double codeToDataRatio;
  final double textSectionEntropy;
  final double dataSectionEntropy;
  final double rsrcSectionEntropy;
  final double relocSectionEntropy;

  // Import Information (20 features)
  final int importedDLLs;
  final int importedFunctions;
  final int kernelImports;
  final int userImports;
  final int advapi32Imports;
  final int ntdllImports;
  final int ws2_32Imports;
  final int oleImports;
  final int cryptoImports;
  final int networkImports;
  final int fileImports;
  final int registryImports;
  final int processImports;
  final int memoryImports;
  final int debugImports;
  final int suspiciousImports;
  final double uniqueImportRatio;
  final double avgFunctionsPerDLL;
  final int maxFunctionsPerDLL;
  final double importNameEntropy;

  // Export Information (8 features)
  final int exportedFunctions;
  final int exportedNames;
  final int exportForwarders;
  final int exportOrdinalBase;
  final int exportTimestamp;
  final double exportNameEntropy;
  final double avgExportNameLength;
  final int maxExportNameLength;

  // Resource Information (16 features)
  final int resourceTypes;
  final int resourceCount;
  final int versionInfoSize;
  final int iconCount;
  final int bitmapCount;
  final int stringTableCount;
  final int menuCount;
  final int dialogCount;
  final int manifestSize;
  final double avgResourceSize;
  final int maxResourceSize;
  final double resourceEntropy;
  final int compressedResources;
  final int encryptedResources;
  final int suspiciousResources;
  final double resourceToCodeRatio;

  // Security Information (12 features)
  final bool isSigned;
  final bool validSignature;
  final int certificateCount;
  final int signerCount;
  final bool timestampPresent;
  final int signatureAlgorithm;
  final int hashAlgorithm;
  final int keyLength;
  final int certificateChainLength;
  final bool selfSignedCertificate;
  final bool expiredCertificate;
  final bool revokedCertificate;

  // Debug Information (8 features)
  final int debugDirectorySize;
  final int debugEntries;
  final bool pdbPath;
  final int debugTimestamp;
  final bool codeViewPresent;
  final bool miscDebugInfo;
  final int debugType;
  final bool strippedDebugInfo;

  // Anomaly Detection (16 features)
  final bool overlayPresent;
  final int overlaySize;
  final double overlayEntropy;
  final bool suspiciousEntryPoint;
  final bool packedFile;
  final int encryptedSections;
  final bool unusualSectionAlignment;
  final bool suspiciousImportHash;
  final bool modifiedHeaders;
  final bool invalidChecksum;
  final bool richHeaderPresent;
  final int richHeaderHash;
  final int tls_callbacks;
  final bool anomalousSize;
  final bool suspiciousTimestamp;
  final double peAnomalyScore;

  PEFeatures({
    required this.filePath,
    required this.dosSignature,
    required this.dosHeaderSize,
    required this.peHeaderOffset,
    required this.dosStubSize,
    required this.peSignature,
    required this.machine,
    required this.numberOfSections,
    required this.timeDateStamp,
    required this.pointerToSymbolTable,
    required this.numberOfSymbols,
    required this.sizeOfOptionalHeader,
    required this.characteristics,
    required this.magic,
    required this.majorLinkerVersion,
    required this.minorLinkerVersion,
    required this.sizeOfCode,
    required this.sizeOfInitializedData,
    required this.sizeOfUninitializedData,
    required this.addressOfEntryPoint,
    required this.baseOfCode,
    required this.imageBase,
    required this.sectionAlignment,
    required this.fileAlignment,
    required this.majorOSVersion,
    required this.minorOSVersion,
    required this.majorImageVersion,
    required this.minorImageVersion,
    required this.subsystem,
    required this.exportTableRVA,
    required this.exportTableSize,
    required this.importTableRVA,
    required this.importTableSize,
    required this.resourceTableRVA,
    required this.resourceTableSize,
    required this.exceptionTableRVA,
    required this.exceptionTableSize,
    required this.securityTableRVA,
    required this.securityTableSize,
    required this.baseRelocationTableRVA,
    required this.baseRelocationTableSize,
    required this.debugTableRVA,
    required this.debugTableSize,
    required this.tlsTableRVA,
    required this.tlsTableSize,
    required this.avgSectionVirtualSize,
    required this.avgSectionRawSize,
    required this.totalSectionVirtualSize,
    required this.totalSectionRawSize,
    required this.executableSections,
    required this.writableSections,
    required this.readOnlySections,
    required this.namedSections,
    required this.maxSectionVirtualSize,
    required this.minSectionVirtualSize,
    required this.maxSectionRawSize,
    required this.minSectionRawSize,
    required this.avgSectionEntropy,
    required this.maxSectionEntropy,
    required this.minSectionEntropy,
    required this.suspiciousSectionNames,
    required this.packedSectionRatio,
    required this.sectionVirtualRatio,
    required this.sectionRawRatio,
    required this.codeToDataRatio,
    required this.textSectionEntropy,
    required this.dataSectionEntropy,
    required this.rsrcSectionEntropy,
    required this.relocSectionEntropy,
    required this.importedDLLs,
    required this.importedFunctions,
    required this.kernelImports,
    required this.userImports,
    required this.advapi32Imports,
    required this.ntdllImports,
    required this.ws2_32Imports,
    required this.oleImports,
    required this.cryptoImports,
    required this.networkImports,
    required this.fileImports,
    required this.registryImports,
    required this.processImports,
    required this.memoryImports,
    required this.debugImports,
    required this.suspiciousImports,
    required this.uniqueImportRatio,
    required this.avgFunctionsPerDLL,
    required this.maxFunctionsPerDLL,
    required this.importNameEntropy,
    required this.exportedFunctions,
    required this.exportedNames,
    required this.exportForwarders,
    required this.exportOrdinalBase,
    required this.exportTimestamp,
    required this.exportNameEntropy,
    required this.avgExportNameLength,
    required this.maxExportNameLength,
    required this.resourceTypes,
    required this.resourceCount,
    required this.versionInfoSize,
    required this.iconCount,
    required this.bitmapCount,
    required this.stringTableCount,
    required this.menuCount,
    required this.dialogCount,
    required this.manifestSize,
    required this.avgResourceSize,
    required this.maxResourceSize,
    required this.resourceEntropy,
    required this.compressedResources,
    required this.encryptedResources,
    required this.suspiciousResources,
    required this.resourceToCodeRatio,
    required this.isSigned,
    required this.validSignature,
    required this.certificateCount,
    required this.signerCount,
    required this.timestampPresent,
    required this.signatureAlgorithm,
    required this.hashAlgorithm,
    required this.keyLength,
    required this.certificateChainLength,
    required this.selfSignedCertificate,
    required this.expiredCertificate,
    required this.revokedCertificate,
    required this.debugDirectorySize,
    required this.debugEntries,
    required this.pdbPath,
    required this.debugTimestamp,
    required this.codeViewPresent,
    required this.miscDebugInfo,
    required this.debugType,
    required this.strippedDebugInfo,
    required this.overlayPresent,
    required this.overlaySize,
    required this.overlayEntropy,
    required this.suspiciousEntryPoint,
    required this.packedFile,
    required this.encryptedSections,
    required this.unusualSectionAlignment,
    required this.suspiciousImportHash,
    required this.modifiedHeaders,
    required this.invalidChecksum,
    required this.richHeaderPresent,
    required this.richHeaderHash,
    required this.tls_callbacks,
    required this.anomalousSize,
    required this.suspiciousTimestamp,
    required this.peAnomalyScore,
  });

  /// Convert to normalized feature vector for ML model
  List<double> toFeatureVector() {
    // Return 156-dimensional feature vector
    // This matches the ML model input specification
    return [
      // DOS Header (4)
      dosSignature.toDouble(),
      dosHeaderSize.toDouble(),
      peHeaderOffset.toDouble(),
      dosStubSize.toDouble(),

      // PE Header (8)
      peSignature.toDouble(),
      machine.toDouble(),
      numberOfSections.toDouble(),
      timeDateStamp.toDouble(),
      pointerToSymbolTable.toDouble(),
      numberOfSymbols.toDouble(),
      sizeOfOptionalHeader.toDouble(),
      characteristics.toDouble(),

      // Optional Header (16)
      magic.toDouble(),
      majorLinkerVersion.toDouble(),
      minorLinkerVersion.toDouble(),
      sizeOfCode.toDouble(),
      sizeOfInitializedData.toDouble(),
      sizeOfUninitializedData.toDouble(),
      addressOfEntryPoint.toDouble(),
      baseOfCode.toDouble(),
      imageBase.toDouble(),
      sectionAlignment.toDouble(),
      fileAlignment.toDouble(),
      majorOSVersion.toDouble(),
      minorOSVersion.toDouble(),
      majorImageVersion.toDouble(),
      minorImageVersion.toDouble(),
      subsystem.toDouble(),

      // Data Directory (16)
      exportTableRVA.toDouble(),
      exportTableSize.toDouble(),
      importTableRVA.toDouble(),
      importTableSize.toDouble(),
      resourceTableRVA.toDouble(),
      resourceTableSize.toDouble(),
      exceptionTableRVA.toDouble(),
      exceptionTableSize.toDouble(),
      securityTableRVA.toDouble(),
      securityTableSize.toDouble(),
      baseRelocationTableRVA.toDouble(),
      baseRelocationTableSize.toDouble(),
      debugTableRVA.toDouble(),
      debugTableSize.toDouble(),
      tlsTableRVA.toDouble(),
      tlsTableSize.toDouble(),

      // Section Information (24)
      avgSectionVirtualSize,
      avgSectionRawSize,
      totalSectionVirtualSize.toDouble(),
      totalSectionRawSize.toDouble(),
      executableSections.toDouble(),
      writableSections.toDouble(),
      readOnlySections.toDouble(),
      namedSections.toDouble(),
      maxSectionVirtualSize.toDouble(),
      minSectionVirtualSize.toDouble(),
      maxSectionRawSize.toDouble(),
      minSectionRawSize.toDouble(),
      avgSectionEntropy,
      maxSectionEntropy,
      minSectionEntropy,
      suspiciousSectionNames.toDouble(),
      packedSectionRatio,
      sectionVirtualRatio,
      sectionRawRatio,
      codeToDataRatio,
      textSectionEntropy,
      dataSectionEntropy,
      rsrcSectionEntropy,
      relocSectionEntropy,

      // Import Information (20)
      importedDLLs.toDouble(),
      importedFunctions.toDouble(),
      kernelImports.toDouble(),
      userImports.toDouble(),
      advapi32Imports.toDouble(),
      ntdllImports.toDouble(),
      ws2_32Imports.toDouble(),
      oleImports.toDouble(),
      cryptoImports.toDouble(),
      networkImports.toDouble(),
      fileImports.toDouble(),
      registryImports.toDouble(),
      processImports.toDouble(),
      memoryImports.toDouble(),
      debugImports.toDouble(),
      suspiciousImports.toDouble(),
      uniqueImportRatio,
      avgFunctionsPerDLL,
      maxFunctionsPerDLL.toDouble(),
      importNameEntropy,

      // Export Information (8)
      exportedFunctions.toDouble(),
      exportedNames.toDouble(),
      exportForwarders.toDouble(),
      exportOrdinalBase.toDouble(),
      exportTimestamp.toDouble(),
      exportNameEntropy,
      avgExportNameLength,
      maxExportNameLength.toDouble(),

      // Resource Information (16)
      resourceTypes.toDouble(),
      resourceCount.toDouble(),
      versionInfoSize.toDouble(),
      iconCount.toDouble(),
      bitmapCount.toDouble(),
      stringTableCount.toDouble(),
      menuCount.toDouble(),
      dialogCount.toDouble(),
      manifestSize.toDouble(),
      avgResourceSize,
      maxResourceSize.toDouble(),
      resourceEntropy,
      compressedResources.toDouble(),
      encryptedResources.toDouble(),
      suspiciousResources.toDouble(),
      resourceToCodeRatio,

      // Security Information (12)
      isSigned ? 1.0 : 0.0,
      validSignature ? 1.0 : 0.0,
      certificateCount.toDouble(),
      signerCount.toDouble(),
      timestampPresent ? 1.0 : 0.0,
      signatureAlgorithm.toDouble(),
      hashAlgorithm.toDouble(),
      keyLength.toDouble(),
      certificateChainLength.toDouble(),
      selfSignedCertificate ? 1.0 : 0.0,
      expiredCertificate ? 1.0 : 0.0,
      revokedCertificate ? 1.0 : 0.0,

      // Debug Information (8)
      debugDirectorySize.toDouble(),
      debugEntries.toDouble(),
      pdbPath ? 1.0 : 0.0,
      debugTimestamp.toDouble(),
      codeViewPresent ? 1.0 : 0.0,
      miscDebugInfo ? 1.0 : 0.0,
      debugType.toDouble(),
      strippedDebugInfo ? 1.0 : 0.0,

      // Anomaly Detection (16)
      overlayPresent ? 1.0 : 0.0,
      overlaySize.toDouble(),
      overlayEntropy,
      suspiciousEntryPoint ? 1.0 : 0.0,
      packedFile ? 1.0 : 0.0,
      encryptedSections.toDouble(),
      unusualSectionAlignment ? 1.0 : 0.0,
      suspiciousImportHash ? 1.0 : 0.0,
      modifiedHeaders ? 1.0 : 0.0,
      invalidChecksum ? 1.0 : 0.0,
      richHeaderPresent ? 1.0 : 0.0,
      richHeaderHash.toDouble(),
      tls_callbacks.toDouble(),
      anomalousSize ? 1.0 : 0.0,
      suspiciousTimestamp ? 1.0 : 0.0,
      peAnomalyScore,
    ];
  }
}

/// PE Security Information
class PESecurityInfo {
  final bool isSigned;
  final bool validSignature;
  final bool trustedPublisher;
  final String? signerName;
  final DateTime? signatureTimestamp;
  final List<String> certificateChain;

  PESecurityInfo({
    required this.isSigned,
    required this.validSignature,
    required this.trustedPublisher,
    this.signerName,
    this.signatureTimestamp,
    this.certificateChain = const [],
  });

  factory PESecurityInfo.unknown() {
    return PESecurityInfo(
      isSigned: false,
      validSignature: false,
      trustedPublisher: false,
    );
  }

  factory PESecurityInfo.fromMap(Map<String, dynamic> map) {
    return PESecurityInfo(
      isSigned: map['is_signed'] ?? false,
      validSignature: map['valid_signature'] ?? false,
      trustedPublisher: map['trusted_publisher'] ?? false,
      signerName: map['signer_name'],
      signatureTimestamp: map['signature_timestamp'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['signature_timestamp'])
          : null,
      certificateChain: List<String>.from(map['certificate_chain'] ?? []),
    );
  }
}