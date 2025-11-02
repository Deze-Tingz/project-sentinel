import 'package:flutter/material.dart';
import 'package:logging/logging.dart';

import '../theme/sentinel_theme.dart';
import '../routes/app_router.dart';
import '../../ui/screens/home_screen.dart';
import '../../ui/screens/scanner_screen.dart';
import '../../ui/screens/quarantine_screen.dart';
import '../../ui/screens/settings_screen.dart';

/// Main Sentinel Application Widget
///
/// Provides:
/// - Material Design 3 theming with Sentinel branding
/// - Navigation routing
/// - Global state management
/// - Error boundary handling
class SentinelApp extends StatefulWidget {
  const SentinelApp({super.key});

  @override
  State<SentinelApp> createState() => _SentinelAppState();
}

class _SentinelAppState extends State<SentinelApp> {
  final _logger = Logger('SentinelApp');
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _logger.info('🚀 Sentinel App initializing...');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sentinel Security Platform',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,

      // Apply Sentinel custom theme
      theme: SentinelTheme.lightTheme,
      darkTheme: SentinelTheme.darkTheme,
      themeMode: ThemeMode.dark, // Default to dark theme for security aesthetic

      // Initial route
      home: const HomeScreen(),

      // Route configuration
      routes: {
        '/home': (context) => const HomeScreen(),
        '/scanner': (context) => const ScannerScreen(),
        '/quarantine': (context) => const QuarantineScreen(),
        '/settings': (context) => const SettingsScreen(),
      },

      // Global error handling
      builder: (context, child) {
        ErrorWidget.builder = (FlutterErrorDetails errorDetails) {
          return _buildErrorWidget(errorDetails);
        };

        return child ?? const SizedBox.shrink();
      },
    );
  }

  /// Custom error widget with Sentinel branding
  Widget _buildErrorWidget(FlutterErrorDetails errorDetails) {
    _logger.severe('🚨 UI Error: ${errorDetails.exception}',
                   errorDetails.exception, errorDetails.stack);

    return Material(
      child: Container(
        color: const Color(0xFF1A1A1A), // Dark background
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.security,
                size: 64,
                color: Color(0xFF00E5FF), // Sentinel cyan
              ),
              const SizedBox(height: 16),
              const Text(
                'Sentinel Error',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'An unexpected error occurred',
                style: TextStyle(
                  color: Colors.grey[400],
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  // Restart the app or navigate to safe state
                  _navigatorKey.currentState?.pushNamedAndRemoveUntil(
                    '/home',
                    (route) => false,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: Colors.black,
                ),
                child: const Text('Return to Safety'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}