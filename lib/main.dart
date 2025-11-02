import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:system_tray/system_tray.dart';
import 'package:logging/logging.dart';

import 'core/app/sentinel_app.dart';
import 'core/services/logging_service.dart';
import 'core/services/initialization_service.dart';

/// Project Sentinel - AI-First Personal Security Platform
/// Entry point for the desktop application
///
/// Architecture: Flutter Desktop with isolate-based scanning
/// Security: Defensive-only, privacy-first, local processing
/// Performance: <100ms ML inference, 95%+ detection accuracy
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize logging
  LoggingService.initialize();
  final logger = Logger('SentinelMain');

  try {
    logger.info('🛡️ Sentinel Security Platform starting...');

    // Initialize window manager for desktop
    await windowManager.ensureInitialized();

    // Configure window properties
    WindowOptions windowOptions = const WindowOptions(
      size: Size(1200, 800),
      minimumSize: Size(800, 600),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
      windowButtonVisibility: true,
    );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });

    // Initialize core services
    await InitializationService.initialize();

    // Setup system tray
    await _setupSystemTray();

    logger.info('✅ Sentinel initialization complete');

    // Launch the app
    runApp(const SentinelApp());

  } catch (e, stackTrace) {
    logger.severe('❌ Failed to initialize Sentinel', e, stackTrace);

    // Show error dialog and exit gracefully
    runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'Sentinel Failed to Initialize',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('Error: $e'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => exit(1),
                child: const Text('Exit'),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

/// Setup system tray for background operation
Future<void> _setupSystemTray() async {
  try {
    final systemTray = SystemTray();

    // Initialize system tray
    await systemTray.initSystemTray(
      title: "Sentinel Security",
      iconPath: "assets/icons/sentinel_tray.ico",
    );

    // Create context menu
    final Menu menu = Menu();
    await menu.buildFrom([
      MenuItemLabel(
        label: 'Show Sentinel',
        onClicked: (menuItem) => windowManager.show(),
      ),
      MenuItemLabel(
        label: 'Run Quick Scan',
        onClicked: (menuItem) => _runQuickScan(),
      ),
      MenuSeparator(),
      MenuItemLabel(
        label: 'Settings',
        onClicked: (menuItem) => _showSettings(),
      ),
      MenuItemLabel(
        label: 'Exit',
        onClicked: (menuItem) => windowManager.close(),
      ),
    ]);

    await systemTray.setContextMenu(menu);

    Logger('SystemTray').info('✅ System tray initialized');

  } catch (e) {
    Logger('SystemTray').warning('⚠️ Failed to setup system tray: $e');
  }
}

/// Trigger quick scan from system tray
void _runQuickScan() {
  // TODO: Implement quick scan trigger
  Logger('SystemTray').info('🔍 Quick scan triggered from tray');
}

/// Show settings from system tray
void _showSettings() {
  // TODO: Implement settings window
  Logger('SystemTray').info('⚙️ Settings opened from tray');
}

/// Graceful exit
void exit(int code) {
  Logger('SentinelMain').info('🚪 Sentinel exiting with code $code');
  // TODO: Cleanup resources, stop background scanning
  // SystemNavigator.pop(); // Use for mobile
}