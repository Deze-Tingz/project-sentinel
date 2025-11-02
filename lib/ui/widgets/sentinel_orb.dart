import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:math' as math;

import '../../core/theme/sentinel_theme.dart';

/// Sentinel Orb - 3D Security Visualization Widget
///
/// Features:
/// - Animated 3D orb with multiple rings
/// - Real-time threat level visualization
/// - Pulse animations for system activity
/// - Interactive gestures for detailed view
/// - Particle effects for scan activity
/// - Glass morphism aesthetic
///
/// Security States:
/// - Protected (green core, calm pulse)
/// - Scanning (blue core, rapid pulse)
/// - Threat Detected (red core, alert pulse)
/// - Quarantine (orange core, containment effect)
/// - Update Available (purple core, update indicator)
class SentinelOrb extends StatefulWidget {
  final SecurityStatus status;
  final double size;
  final bool interactive;
  final VoidCallback? onTap;
  final Stream<ScanProgress>? scanProgress;

  const SentinelOrb({
    super.key,
    required this.status,
    this.size = 200.0,
    this.interactive = true,
    this.onTap,
    this.scanProgress,
  });

  @override
  State<SentinelOrb> createState() => _SentinelOrbState();
}

class _SentinelOrbState extends State<SentinelOrb>
    with TickerProviderStateMixin {

  late AnimationController _rotationController;
  late AnimationController _pulseController;
  late AnimationController _particleController;
  late Animation<double> _rotationAnimation;
  late Animation<double> _pulseAnimation;

  // State variables
  double _scanProgress = 0.0;
  int _threatsDetected = 0;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _listenToScanProgress();
  }

  void _initializeAnimations() {
    // Rotation animation for orb rings
    _rotationController = AnimationController(
      duration: Duration(seconds: widget.status == SecurityStatus.scanning ? 2 : 8),
      vsync: this,
    );
    _rotationAnimation = Tween<double>(
      begin: 0.0,
      end: 2 * math.pi,
    ).animate(CurvedAnimation(
      parent: _rotationController,
      curve: Curves.linear,
    ));

    // Pulse animation for core
    _pulseController = AnimationController(
      duration: Duration(milliseconds: widget.status == SecurityStatus.scanning ? 800 : 2000),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(
      begin: 0.8,
      end: 1.2,
    ).animate(CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    ));

    // Particle animation for scanning effects
    _particleController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );

    // Start animations
    _rotationController.repeat();
    _pulseController.repeat(reverse: true);

    if (widget.status == SecurityStatus.scanning) {
      _particleController.repeat();
    }
  }

  void _listenToScanProgress() {
    widget.scanProgress?.listen((progress) {
      setState(() {
        _scanProgress = progress.progress;
        _threatsDetected = progress.threatsDetected;
      });
    });
  }

  @override
  void didUpdateWidget(SentinelOrb oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.status != widget.status) {
      _updateAnimationsForStatus();
    }
  }

  void _updateAnimationsForStatus() {
    // Update animation speeds based on security status
    _rotationController.duration = Duration(
      seconds: widget.status == SecurityStatus.scanning ? 2 : 8,
    );

    _pulseController.duration = Duration(
      milliseconds: widget.status == SecurityStatus.scanning ? 800 : 2000,
    );

    // Start/stop particle effects
    if (widget.status == SecurityStatus.scanning) {
      _particleController.repeat();
    } else {
      _particleController.stop();
    }
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _pulseController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.interactive ? widget.onTap : null,
        child: Container(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Background glow
              _buildBackgroundGlow(),

              // Outer ring
              _buildOrbitRing(
                radius: widget.size * 0.45,
                thickness: 2.0,
                speed: 1.0,
                opacity: 0.6,
              ),

              // Middle ring
              _buildOrbitRing(
                radius: widget.size * 0.35,
                thickness: 3.0,
                speed: -0.7,
                opacity: 0.8,
              ),

              // Inner ring
              _buildOrbitRing(
                radius: widget.size * 0.25,
                thickness: 1.5,
                speed: 1.2,
                opacity: 0.7,
              ),

              // Core orb
              _buildCoreOrb(),

              // Particle effects
              if (widget.status == SecurityStatus.scanning) _buildParticleEffects(),

              // Scan progress indicator
              if (widget.status == SecurityStatus.scanning) _buildScanProgress(),

              // Status indicator
              _buildStatusIndicator(),

              // Interaction overlay
              if (_isHovered) _buildHoverOverlay(),
            ],
          ),
        ),
      ),
    ).animate(
      effects: [
        if (_isHovered) ScaleEffect(
          duration: 200.ms,
          begin: const Offset(1.0, 1.0),
          end: const Offset(1.05, 1.05),
        ),
      ],
    );
  }

  Widget _buildBackgroundGlow() {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Container(
          width: widget.size * _pulseAnimation.value,
          height: widget.size * _pulseAnimation.value,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                _getStatusColor().withOpacity(0.1),
                _getStatusColor().withOpacity(0.05),
                Colors.transparent,
              ],
              stops: const [0.0, 0.7, 1.0],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOrbitRing({
    required double radius,
    required double thickness,
    required double speed,
    required double opacity,
  }) {
    return AnimatedBuilder(
      animation: _rotationAnimation,
      builder: (context, child) {
        return Transform.rotate(
          angle: _rotationAnimation.value * speed,
          child: Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: _getStatusColor().withOpacity(opacity),
                width: thickness,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCoreOrb() {
    return AnimatedBuilder(
      animation: Listenable.merge([_pulseAnimation, _rotationAnimation]),
      builder: (context, child) {
        return Container(
          width: widget.size * 0.15 * _pulseAnimation.value,
          height: widget.size * 0.15 * _pulseAnimation.value,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                _getStatusColor(),
                _getStatusColor().withOpacity(0.8),
                _getStatusColor().withOpacity(0.4),
              ],
              stops: const [0.0, 0.7, 1.0],
            ),
            boxShadow: [
              BoxShadow(
                color: _getStatusColor().withOpacity(0.5),
                blurRadius: 20,
                spreadRadius: 5,
              ),
            ],
          ),
          child: _buildCoreDetails(),
        );
      },
    );
  }

  Widget _buildCoreDetails() {
    switch (widget.status) {
      case SecurityStatus.protected:
        return const Icon(
          Icons.security,
          color: Colors.white,
          size: 16,
        );
      case SecurityStatus.scanning:
        return const Icon(
          Icons.search,
          color: Colors.white,
          size: 16,
        );
      case SecurityStatus.threat:
        return const Icon(
          Icons.warning,
          color: Colors.white,
          size: 16,
        );
      case SecurityStatus.quarantine:
        return const Icon(
          Icons.lock,
          color: Colors.white,
          size: 16,
        );
      case SecurityStatus.update:
        return const Icon(
          Icons.system_update,
          color: Colors.white,
          size: 16,
        );
    }
  }

  Widget _buildParticleEffects() {
    return AnimatedBuilder(
      animation: _particleController,
      builder: (context, child) {
        return CustomPaint(
          size: Size(widget.size, widget.size),
          painter: ParticlePainter(
            progress: _particleController.value,
            particleColor: _getStatusColor(),
          ),
        );
      },
    );
  }

  Widget _buildScanProgress() {
    return Positioned(
      bottom: 10,
      child: Container(
        width: widget.size * 0.8,
        height: 4,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          color: Colors.white.withOpacity(0.2),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: _scanProgress,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: _getStatusColor(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator() {
    return Positioned(
      top: 10,
      right: 10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Colors.black.withOpacity(0.7),
        ),
        child: Text(
          _getStatusText(),
          style: TextStyle(
            color: _getStatusColor(),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildHoverOverlay() {
    return Positioned.fill(
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: SentinelTheme.primaryCyan.withOpacity(0.5),
            width: 2,
          ),
        ),
        child: const Center(
          child: Icon(
            Icons.touch_app,
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
    );
  }

  Color _getStatusColor() {
    switch (widget.status) {
      case SecurityStatus.protected:
        return SentinelColors.statusProtected;
      case SecurityStatus.scanning:
        return SentinelColors.statusScanning;
      case SecurityStatus.threat:
        return SentinelColors.statusThreat;
      case SecurityStatus.quarantine:
        return SentinelColors.statusQuarantine;
      case SecurityStatus.update:
        return SentinelColors.statusUpdate;
    }
  }

  String _getStatusText() {
    switch (widget.status) {
      case SecurityStatus.protected:
        return 'PROTECTED';
      case SecurityStatus.scanning:
        return 'SCANNING';
      case SecurityStatus.threat:
        return _threatsDetected > 0 ? '$_threatsDetected THREATS' : 'THREAT';
      case SecurityStatus.quarantine:
        return 'QUARANTINE';
      case SecurityStatus.update:
        return 'UPDATE';
    }
  }
}

/// Custom painter for particle effects
class ParticlePainter extends CustomPainter {
  final double progress;
  final Color particleColor;
  final int particleCount = 20;

  ParticlePainter({
    required this.progress,
    required this.particleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = particleColor
      ..style = PaintingStyle.fill;

    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    for (int i = 0; i < particleCount; i++) {
      final angle = (i / particleCount) * 2 * math.pi;
      final radiusProgress = (progress + (i / particleCount)) % 1.0;
      final radius = maxRadius * 0.2 + (maxRadius * 0.3 * radiusProgress);

      final x = center.dx + radius * math.cos(angle);
      final y = center.dy + radius * math.sin(angle);

      final opacity = 1.0 - radiusProgress;
      paint.color = particleColor.withOpacity(opacity * 0.8);

      canvas.drawCircle(Offset(x, y), 2.0 * (1.0 - radiusProgress), paint);
    }
  }

  @override
  bool shouldRepaint(ParticlePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// Security status enumeration
enum SecurityStatus {
  protected,
  scanning,
  threat,
  quarantine,
  update,
}

/// Scan progress data for orb updates
class ScanProgress {
  final double progress;
  final int threatsDetected;
  final String currentFile;

  ScanProgress({
    required this.progress,
    required this.threatsDetected,
    required this.currentFile,
  });
}