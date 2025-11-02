import 'package:logging/logging.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../database/database_service.dart';
import '../../ml/services/model_service.dart';
import '../security/crypto_service.dart';
import '../scanner/scanner_service.dart';
import '../quarantine/quarantine_service.dart';
import '../updater/update_service.dart';

/// Service responsible for initializing all Sentinel components
///
/// Initialization order is critical for security and functionality:
/// 1. Database and storage
/// 2. Cryptography services
/// 3. ML models
/// 4. Scanner and quarantine
/// 5. Update service
/// 6. Background monitoring
class InitializationService {
  static final _logger = Logger('InitializationService');
  static bool _initialized = false;

  /// Initialize all Sentinel services in the correct order
  static Future<void> initialize() async {
    if (_initialized) {
      _logger.info('⚠️ Sentinel already initialized, skipping...');
      return;
    }

    _logger.info('🔧 Initializing Sentinel services...');

    try {
      // 1. Initialize database and storage
      await _initializeDatabase();

      // 2. Initialize cryptography services
      await _initializeCrypto();

      // 3. Initialize ML models
      await _initializeML();

      // 4. Initialize scanner and quarantine
      await _initializeScanner();
      await _initializeQuarantine();

      // 5. Initialize update service
      await _initializeUpdater();

      // 6. Start background monitoring
      await _startBackgroundMonitoring();

      _initialized = true;
      _logger.info('✅ Sentinel initialization complete');

    } catch (e, stackTrace) {
      _logger.severe('❌ Sentinel initialization failed', e, stackTrace);
      rethrow;
    }
  }

  /// Initialize database service
  static Future<void> _initializeDatabase() async {
    _logger.info('🗄️ Initializing database...');

    try {
      // Initialize SQLite FFI for desktop
      sqfliteFfiInit();

      // Initialize database service
      await DatabaseService.initialize();

      _logger.info('✅ Database initialized');
    } catch (e) {
      _logger.severe('❌ Database initialization failed: $e');
      rethrow;
    }
  }

  /// Initialize cryptography services
  static Future<void> _initializeCrypto() async {
    _logger.info('🔐 Initializing cryptography...');

    try {
      await CryptoService.initialize();
      _logger.info('✅ Cryptography initialized');
    } catch (e) {
      _logger.severe('❌ Cryptography initialization failed: $e');
      rethrow;
    }
  }

  /// Initialize ML models and TFLite
  static Future<void> _initializeML() async {
    _logger.info('🧠 Initializing ML models...');

    try {
      await ModelService.initialize();
      _logger.info('✅ ML models initialized');
    } catch (e) {
      _logger.severe('❌ ML initialization failed: $e');
      rethrow;
    }
  }

  /// Initialize scanner service
  static Future<void> _initializeScanner() async {
    _logger.info('🔍 Initializing scanner...');

    try {
      await ScannerService.initialize();
      _logger.info('✅ Scanner initialized');
    } catch (e) {
      _logger.severe('❌ Scanner initialization failed: $e');
      rethrow;
    }
  }

  /// Initialize quarantine service
  static Future<void> _initializeQuarantine() async {
    _logger.info('🔒 Initializing quarantine...');

    try {
      await QuarantineService.initialize();
      _logger.info('✅ Quarantine initialized');
    } catch (e) {
      _logger.severe('❌ Quarantine initialization failed: $e');
      rethrow;
    }
  }

  /// Initialize update service
  static Future<void> _initializeUpdater() async {
    _logger.info('🔄 Initializing updater...');

    try {
      await UpdateService.initialize();
      _logger.info('✅ Updater initialized');
    } catch (e) {
      _logger.severe('❌ Updater initialization failed: $e');
      rethrow;
    }
  }

  /// Start background monitoring services
  static Future<void> _startBackgroundMonitoring() async {
    _logger.info('👁️ Starting background monitoring...');

    try {
      // Start real-time file system monitoring
      await ScannerService.startRealTimeMonitoring();

      // Start periodic system health checks
      _startSystemHealthChecks();

      _logger.info('✅ Background monitoring started');
    } catch (e) {
      _logger.severe('❌ Background monitoring failed: $e');
      rethrow;
    }
  }

  /// Start periodic system health checks
  static void _startSystemHealthChecks() {
    // Check system health every 5 minutes
    Stream.periodic(const Duration(minutes: 5)).listen((_) async {
      try {
        await _performSystemHealthCheck();
      } catch (e) {
        _logger.warning('⚠️ System health check failed: $e');
      }
    });
  }

  /// Perform system health check
  static Future<void> _performSystemHealthCheck() async {
    final healthMetrics = <String, dynamic>{};

    // Check memory usage
    // TODO: Implement memory monitoring

    // Check ML model status
    healthMetrics['ml_model_loaded'] = ModelService.isModelLoaded;

    // Check database connectivity
    healthMetrics['database_healthy'] = await DatabaseService.healthCheck();

    // Check quarantine integrity
    healthMetrics['quarantine_healthy'] = await QuarantineService.healthCheck();

    // Log health status
    _logger.info('💓 System health: ${healthMetrics.toString()}');
  }

  /// Shutdown all services gracefully
  static Future<void> shutdown() async {
    if (!_initialized) return;

    _logger.info('🛑 Shutting down Sentinel services...');

    try {
      // Stop background monitoring
      await ScannerService.stopRealTimeMonitoring();

      // Close database connections
      await DatabaseService.close();

      // Cleanup ML resources
      await ModelService.cleanup();

      _initialized = false;
      _logger.info('✅ Sentinel shutdown complete');

    } catch (e) {
      _logger.severe('❌ Shutdown failed: $e');
    }
  }

  /// Check if Sentinel is fully initialized
  static bool get isInitialized => _initialized;
}