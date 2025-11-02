import 'package:flutter/material.dart';

/// Navigation routes for Sentinel application
class AppRouter {
  static const String home = '/home';
  static const String scanner = '/scanner';
  static const String quarantine = '/quarantine';
  static const String settings = '/settings';
  static const String about = '/about';

  /// Generate route configuration
  static Route<dynamic> generateRoute(RouteSettings routeSettings) {
    switch (routeSettings.name) {
      case home:
        return _createRoute(const Text('Home Screen')); // TODO: Replace with actual HomeScreen
      case scanner:
        return _createRoute(const Text('Scanner Screen')); // TODO: Replace with actual ScannerScreen
      case quarantine:
        return _createRoute(const Text('Quarantine Screen')); // TODO: Replace with actual QuarantineScreen
      case AppRouter.settings:
        return _createRoute(const Text('Settings Screen')); // TODO: Replace with actual SettingsScreen
      default:
        return _createRoute(const Text('404 - Page Not Found'));
    }
  }

  /// Create route with custom transition
  static PageRoute _createRoute(Widget page) {
    return PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(1.0, 0.0);
        const end = Offset.zero;
        const curve = Curves.ease;

        var tween = Tween(begin: begin, end: end).chain(
          CurveTween(curve: curve),
        );

        return SlideTransition(
          position: animation.drive(tween),
          child: child,
        );
      },
    );
  }
}