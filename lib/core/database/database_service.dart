import 'dart:io';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../services/logging_service.dart';

/// Database Service for Sentinel Security Platform
///
/// Features:
/// - SQLite database for local data persistence
/// - Scan history and threat tracking
/// - Configuration and settings storage
/// - Performance metrics and analytics
/// - User preferences and customization
/// - Quarantine metadata (separate from quarantine service)
///
/// Tables:
/// - scan_history: Historical scan results
/// - threat_detections: Detected threats log
/// - configuration: App settings and preferences
/// - performance_metrics: System performance data
/// - update_history: Software update log
/// - user_sessions: Usage analytics (opt-in)
class DatabaseService {
  static final _logger = Logger('DatabaseService');
  static Database? _database;
  static bool _initialized = false;
  static String? _databasePath;

  // Database version for migrations
  static const int _databaseVersion = 1;
  static const String _databaseName = 'sentinel_security.db';

  /// Initialize the database service
  static Future<void> initialize() async {
    if (_initialized) return;

    _logger.info('🗄️ Initializing Database Service...');

    try {
      // Setup database directory
      await _setupDatabaseDirectory();

      // Open database with migrations
      await _openDatabase();

      // Verify database integrity
      await _verifyDatabaseIntegrity();

      // Cleanup old data
      await _performMaintenance();

      _initialized = true;
      _logger.info('✅ Database Service initialized');

    } catch (e, stackTrace) {
      _logger.severe('❌ Database Service initialization failed', e, stackTrace);
      rethrow;
    }
  }

  /// Setup database directory
  static Future<void> _setupDatabaseDirectory() async {
    final appDir = await getApplicationSupportDirectory();
    final dbDir = Directory(path.join(appDir.path, 'database'));

    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
      _logger.info('📁 Created database directory: ${dbDir.path}');
    }

    _databasePath = path.join(dbDir.path, _databaseName);
    _logger.info('📍 Database path: $_databasePath');
  }

  /// Open database and run migrations
  static Future<void> _openDatabase() async {
    if (_databasePath == null) {
      throw Exception('Database path not initialized');
    }

    _database = await databaseFactoryFfi.openDatabase(
      _databasePath!,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: _createDatabase,
        onUpgrade: _upgradeDatabase,
        onOpen: _onDatabaseOpen,
      ),
    );

    _logger.info('🗄️ Database opened successfully');
  }

  /// Create database tables (first-time setup)
  static Future<void> _createDatabase(Database db, int version) async {
    _logger.info('🏗️ Creating database tables...');

    // Scan history table
    await db.execute('''
      CREATE TABLE scan_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scan_type TEXT NOT NULL,
        start_time INTEGER NOT NULL,
        end_time INTEGER,
        files_scanned INTEGER DEFAULT 0,
        threats_detected INTEGER DEFAULT 0,
        scan_duration_ms INTEGER,
        scan_path TEXT,
        status TEXT NOT NULL DEFAULT 'running',
        error_message TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') * 1000)
      )
    ''');

    // Threat detections table
    await db.execute('''
      CREATE TABLE threat_detections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        file_path TEXT NOT NULL,
        file_hash TEXT,
        threat_type TEXT NOT NULL,
        confidence REAL NOT NULL,
        ml_score REAL,
        yara_matches TEXT,
        detection_method TEXT NOT NULL,
        quarantined BOOLEAN DEFAULT FALSE,
        false_positive BOOLEAN DEFAULT FALSE,
        resolved BOOLEAN DEFAULT FALSE,
        scan_id INTEGER,
        detected_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') * 1000),
        FOREIGN KEY (scan_id) REFERENCES scan_history (id)
      )
    ''');

    // Configuration table
    await db.execute('''
      CREATE TABLE configuration (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        value_type TEXT NOT NULL DEFAULT 'string',
        description TEXT,
        category TEXT DEFAULT 'general',
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') * 1000)
      )
    ''');

    // Performance metrics table
    await db.execute('''
      CREATE TABLE performance_metrics (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        metric_type TEXT NOT NULL,
        metric_value REAL NOT NULL,
        metric_unit TEXT,
        context_data TEXT,
        recorded_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') * 1000)
      )
    ''');

    // Update history table
    await db.execute('''
      CREATE TABLE update_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        from_version TEXT NOT NULL,
        to_version TEXT NOT NULL,
        update_type TEXT NOT NULL DEFAULT 'app',
        download_size INTEGER,
        install_duration_ms INTEGER,
        success BOOLEAN NOT NULL,
        error_message TEXT,
        rollback_performed BOOLEAN DEFAULT FALSE,
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') * 1000)
      )
    ''');

    // User sessions table (opt-in analytics)
    await db.execute('''
      CREATE TABLE user_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id TEXT NOT NULL UNIQUE,
        start_time INTEGER NOT NULL,
        end_time INTEGER,
        features_used TEXT,
        scans_performed INTEGER DEFAULT 0,
        threats_found INTEGER DEFAULT 0,
        app_version TEXT,
        os_version TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now') * 1000)
      )
    ''');

    // Create indexes for performance
    await _createIndexes(db);

    // Insert default configuration
    await _insertDefaultConfiguration(db);

    _logger.info('✅ Database tables created successfully');
  }

  /// Create database indexes
  static Future<void> _createIndexes(Database db) async {
    await db.execute('CREATE INDEX idx_scan_history_start_time ON scan_history(start_time)');
    await db.execute('CREATE INDEX idx_scan_history_status ON scan_history(status)');
    await db.execute('CREATE INDEX idx_threat_detections_detected_at ON threat_detections(detected_at)');
    await db.execute('CREATE INDEX idx_threat_detections_threat_type ON threat_detections(threat_type)');
    await db.execute('CREATE INDEX idx_threat_detections_quarantined ON threat_detections(quarantined)');
    await db.execute('CREATE INDEX idx_performance_metrics_recorded_at ON performance_metrics(recorded_at)');
    await db.execute('CREATE INDEX idx_performance_metrics_type ON performance_metrics(metric_type)');
    await db.execute('CREATE INDEX idx_configuration_category ON configuration(category)');
  }

  /// Insert default configuration values
  static Future<void> _insertDefaultConfiguration(Database db) async {
    final defaultConfig = [
      {'key': 'realtime_protection', 'value': 'true', 'value_type': 'boolean', 'description': 'Enable real-time file monitoring', 'category': 'security'},
      {'key': 'auto_quarantine', 'value': 'true', 'value_type': 'boolean', 'description': 'Automatically quarantine high-confidence threats', 'category': 'security'},
      {'key': 'ml_threshold', 'value': '0.7', 'value_type': 'double', 'description': 'ML detection confidence threshold', 'category': 'detection'},
      {'key': 'scan_archives', 'value': 'true', 'value_type': 'boolean', 'description': 'Scan inside ZIP and other archives', 'category': 'scanning'},
      {'key': 'max_file_size_mb', 'value': '100', 'value_type': 'int', 'description': 'Maximum file size to scan in MB', 'category': 'scanning'},
      {'key': 'update_check_interval', 'value': '6', 'value_type': 'int', 'description': 'Hours between update checks', 'category': 'updates'},
      {'key': 'telemetry_enabled', 'value': 'false', 'value_type': 'boolean', 'description': 'Enable anonymous usage analytics', 'category': 'privacy'},
      {'key': 'log_level', 'value': 'INFO', 'value_type': 'string', 'description': 'Logging verbosity level', 'category': 'diagnostics'},
      {'key': 'quarantine_retention_days', 'value': '30', 'value_type': 'int', 'description': 'Days to keep quarantined files', 'category': 'security'},
      {'key': 'performance_monitoring', 'value': 'true', 'value_type': 'boolean', 'description': 'Monitor and log performance metrics', 'category': 'diagnostics'},
    ];

    for (final config in defaultConfig) {
      await db.insert('configuration', config);
    }
  }

  /// Upgrade database schema
  static Future<void> _upgradeDatabase(Database db, int oldVersion, int newVersion) async {
    _logger.info('⬆️ Upgrading database from version $oldVersion to $newVersion');

    // Handle database migrations here
    // For now, just log the upgrade
    // In future versions, add migration logic

    _logger.info('✅ Database upgrade completed');
  }

  /// Called when database is opened
  static Future<void> _onDatabaseOpen(Database db) async {
    // Enable foreign key constraints
    await db.execute('PRAGMA foreign_keys = ON');

    // Optimize SQLite performance
    await db.execute('PRAGMA journal_mode = WAL');
    await db.execute('PRAGMA synchronous = NORMAL');
    await db.execute('PRAGMA cache_size = -64000'); // 64MB cache
    await db.execute('PRAGMA temp_store = MEMORY');
  }

  /// Verify database integrity
  static Future<void> _verifyDatabaseIntegrity() async {
    if (_database == null) return;

    try {
      // Check database integrity
      final result = await _database!.rawQuery('PRAGMA integrity_check');
      final integrity = result.first['integrity_check'] as String;

      if (integrity != 'ok') {
        throw Exception('Database integrity check failed: $integrity');
      }

      // Verify table existence
      final tables = await _database!.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
      );

      final expectedTables = [
        'scan_history', 'threat_detections', 'configuration',
        'performance_metrics', 'update_history', 'user_sessions'
      ];

      for (final expectedTable in expectedTables) {
        if (!tables.any((table) => table['name'] == expectedTable)) {
          throw Exception('Missing table: $expectedTable');
        }
      }

      _logger.info('✅ Database integrity verified');

    } catch (e) {
      _logger.severe('❌ Database integrity check failed: $e');
      rethrow;
    }
  }

  /// Perform database maintenance
  static Future<void> _performMaintenance() async {
    if (_database == null) return;

    try {
      // Clean up old performance metrics (keep last 7 days)
      final cutoffTime = DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;

      final deletedMetrics = await _database!.delete(
        'performance_metrics',
        where: 'recorded_at < ?',
        whereArgs: [cutoffTime],
      );

      if (deletedMetrics > 0) {
        _logger.info('🧹 Cleaned up $deletedMetrics old performance metrics');
      }

      // Clean up old scan history (keep last 100 scans)
      final oldScans = await _database!.rawQuery('''
        SELECT id FROM scan_history
        ORDER BY start_time DESC
        LIMIT -1 OFFSET 100
      ''');

      if (oldScans.isNotEmpty) {
        final oldScanIds = oldScans.map((scan) => scan['id']).join(',');
        await _database!.rawDelete('DELETE FROM scan_history WHERE id IN ($oldScanIds)');
        _logger.info('🧹 Cleaned up ${oldScans.length} old scan records');
      }

      // Vacuum database to reclaim space
      await _database!.execute('VACUUM');

      _logger.info('✅ Database maintenance completed');

    } catch (e) {
      _logger.warning('⚠️ Database maintenance failed: $e');
    }
  }

  /// Record a scan session
  static Future<int> recordScanStart({
    required String scanType,
    required String scanPath,
  }) async {
    if (_database == null) throw StateError('Database not initialized');

    final scanId = await _database!.insert('scan_history', {
      'scan_type': scanType,
      'start_time': DateTime.now().millisecondsSinceEpoch,
      'scan_path': scanPath,
      'status': 'running',
    });

    _logger.info('📊 Scan session started: ID $scanId');
    return scanId;
  }

  /// Update scan completion
  static Future<void> recordScanComplete({
    required int scanId,
    required int filesScanned,
    required int threatsDetected,
    String? errorMessage,
  }) async {
    if (_database == null) throw StateError('Database not initialized');

    final endTime = DateTime.now().millisecondsSinceEpoch;

    // Get start time to calculate duration
    final scan = await _database!.query(
      'scan_history',
      where: 'id = ?',
      whereArgs: [scanId],
    );

    if (scan.isEmpty) {
      _logger.warning('⚠️ Scan ID $scanId not found');
      return;
    }

    final startTime = scan.first['start_time'] as int;
    final duration = endTime - startTime;

    await _database!.update(
      'scan_history',
      {
        'end_time': endTime,
        'files_scanned': filesScanned,
        'threats_detected': threatsDetected,
        'scan_duration_ms': duration,
        'status': errorMessage != null ? 'error' : 'completed',
        'error_message': errorMessage,
      },
      where: 'id = ?',
      whereArgs: [scanId],
    );

    _logger.info('📊 Scan session completed: ID $scanId, Files: $filesScanned, Threats: $threatsDetected');
  }

  /// Record threat detection
  static Future<void> recordThreatDetection({
    required String filePath,
    required String threatType,
    required double confidence,
    required String detectionMethod,
    String? fileHash,
    double? mlScore,
    List<String>? yaraMatches,
    bool quarantined = false,
    int? scanId,
  }) async {
    if (_database == null) throw StateError('Database not initialized');

    await _database!.insert('threat_detections', {
      'file_path': filePath,
      'file_hash': fileHash,
      'threat_type': threatType,
      'confidence': confidence,
      'ml_score': mlScore,
      'yara_matches': yaraMatches?.join(','),
      'detection_method': detectionMethod,
      'quarantined': quarantined ? 1 : 0,
      'scan_id': scanId,
    });

    // Log security event
    LoggingService.logThreatDetection(filePath, threatType, confidence);
  }

  /// Record performance metric
  static Future<void> recordPerformanceMetric({
    required String metricType,
    required double value,
    String? unit,
    Map<String, dynamic>? context,
  }) async {
    if (_database == null) throw StateError('Database not initialized');

    // Check if performance monitoring is enabled
    final perfEnabled = await getConfigurationBool('performance_monitoring', true);
    if (!perfEnabled) return;

    await _database!.insert('performance_metrics', {
      'metric_type': metricType,
      'metric_value': value,
      'metric_unit': unit,
      'context_data': context != null ? context.toString() : null,
    });
  }

  /// Get configuration value
  static Future<String?> getConfiguration(String key) async {
    if (_database == null) throw StateError('Database not initialized');

    final result = await _database!.query(
      'configuration',
      where: 'key = ?',
      whereArgs: [key],
    );

    return result.isNotEmpty ? result.first['value'] as String : null;
  }

  /// Get configuration as boolean
  static Future<bool> getConfigurationBool(String key, bool defaultValue) async {
    final value = await getConfiguration(key);
    return value?.toLowerCase() == 'true' ? true : defaultValue;
  }

  /// Get configuration as integer
  static Future<int> getConfigurationInt(String key, int defaultValue) async {
    final value = await getConfiguration(key);
    return int.tryParse(value ?? '') ?? defaultValue;
  }

  /// Get configuration as double
  static Future<double> getConfigurationDouble(String key, double defaultValue) async {
    final value = await getConfiguration(key);
    return double.tryParse(value ?? '') ?? defaultValue;
  }

  /// Set configuration value
  static Future<void> setConfiguration(String key, String value) async {
    if (_database == null) throw StateError('Database not initialized');

    await _database!.insert(
      'configuration',
      {
        'key': key,
        'value': value,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get recent scan history
  static Future<List<Map<String, dynamic>>> getRecentScans({int limit = 10}) async {
    if (_database == null) throw StateError('Database not initialized');

    return await _database!.query(
      'scan_history',
      orderBy: 'start_time DESC',
      limit: limit,
    );
  }

  /// Get threat detection statistics
  static Future<Map<String, dynamic>> getThreatStatistics() async {
    if (_database == null) throw StateError('Database not initialized');

    final result = await _database!.rawQuery('''
      SELECT
        COUNT(*) as total_threats,
        COUNT(CASE WHEN quarantined = 1 THEN 1 END) as quarantined_threats,
        COUNT(CASE WHEN false_positive = 1 THEN 1 END) as false_positives,
        COUNT(CASE WHEN resolved = 1 THEN 1 END) as resolved_threats,
        COUNT(CASE WHEN detected_at > ? THEN 1 END) as recent_threats
      FROM threat_detections
    ''', [DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch]);

    return result.first;
  }

  /// Health check for database service
  static Future<bool> healthCheck() async {
    try {
      if (_database == null || !_initialized) return false;

      // Try a simple query
      await _database!.rawQuery('SELECT 1');
      return true;

    } catch (e) {
      _logger.warning('⚠️ Database health check failed: $e');
      return false;
    }
  }

  /// Get database statistics
  static Future<Map<String, dynamic>> getDatabaseStatistics() async {
    if (_database == null) throw StateError('Database not initialized');

    final stats = <String, dynamic>{};

    // Table row counts
    final tables = ['scan_history', 'threat_detections', 'configuration', 'performance_metrics'];

    for (final table in tables) {
      final result = await _database!.rawQuery('SELECT COUNT(*) as count FROM $table');
      stats['${table}_count'] = result.first['count'];
    }

    // Database file size
    if (_databasePath != null) {
      final file = File(_databasePath!);
      if (await file.exists()) {
        stats['database_size_bytes'] = await file.length();
      }
    }

    // Last maintenance
    stats['last_maintenance'] = DateTime.now().toIso8601String();

    return stats;
  }

  /// Close database connection
  static Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
      _initialized = false;
      _logger.info('🗄️ Database connection closed');
    }
  }

  /// Cleanup database service
  static Future<void> cleanup() async {
    _logger.info('🧹 Cleaning up Database Service...');

    await close();

    _logger.info('✅ Database Service cleanup complete');
  }
}