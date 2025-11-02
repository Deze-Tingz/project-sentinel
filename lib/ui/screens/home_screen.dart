import 'package:flutter/material.dart';
import 'package:logging/logging.dart';

import '../widgets/sentinel_orb.dart';
import '../widgets/security_dashboard.dart';
import '../widgets/threat_alerts.dart';
import '../../core/theme/sentinel_theme.dart';

/// Home screen - Main dashboard for Sentinel Security Platform
///
/// Features:
/// - Central Sentinel Orb with real-time status
/// - Security metrics dashboard
/// - Quick action buttons
/// - Threat alerts panel
/// - System health indicators
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _logger = Logger('HomeScreen');
  SecurityStatus _currentStatus = SecurityStatus.protected;
  int _threatsDetected = 0;
  int _filesScanned = 0;
  bool _realtimeProtection = true;

  @override
  void initState() {
    super.initState();
    _initializeSecurityStatus();
  }

  void _initializeSecurityStatus() {
    // TODO: Get actual security status from services
    _logger.info('🏠 Home screen initialized');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SentinelTheme.darkBackground,
      body: CustomScrollView(
        slivers: [
          // App Bar
          SliverAppBar(
            expandedHeight: 80.0,
            floating: false,
            pinned: true,
            backgroundColor: SentinelTheme.darkSurface,
            flexibleSpace: FlexibleSpaceBar(
              title: Row(
                children: [
                  Icon(
                    Icons.security,
                    color: SentinelTheme.primaryCyan,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Sentinel Security',
                    style: TextStyle(
                      color: SentinelTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              centerTitle: false,
            ),
            actions: [
              IconButton(
                icon: Icon(
                  _realtimeProtection ? Icons.shield : Icons.shield_outlined,
                  color: _realtimeProtection
                    ? SentinelColors.statusProtected
                    : SentinelTheme.textSecondary,
                ),
                onPressed: _toggleRealtimeProtection,
                tooltip: 'Real-time Protection',
              ),
              IconButton(
                icon: const Icon(Icons.settings),
                color: SentinelTheme.textSecondary,
                onPressed: () => Navigator.pushNamed(context, '/settings'),
              ),
            ],
          ),

          // Main content
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  // Central Sentinel Orb
                  _buildCentralOrb(),

                  const SizedBox(height: 32),

                  // Quick actions
                  _buildQuickActions(),

                  const SizedBox(height: 24),

                  // Security dashboard
                  SecurityDashboard(
                    threatsDetected: _threatsDetected,
                    filesScanned: _filesScanned,
                    realtimeProtection: _realtimeProtection,
                  ),

                  const SizedBox(height: 24),

                  // Threat alerts
                  const ThreatAlerts(),
                ],
              ),
            ),
          ),
        ],
      ),

      // Floating action button for quick scan
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startQuickScan,
        backgroundColor: SentinelTheme.primaryCyan,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.search),
        label: const Text('Quick Scan'),
      ),
    );
  }

  Widget _buildCentralOrb() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: SentinelGradients.panelGradient,
        border: Border.all(
          color: SentinelTheme.darkBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: SentinelTheme.primaryCyan.withOpacity(0.1),
            blurRadius: 20,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        children: [
          // Status text
          Text(
            _getStatusTitle(),
            style: const TextStyle(
              color: SentinelTheme.textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            _getStatusSubtitle(),
            style: const TextStyle(
              color: SentinelTheme.textSecondary,
              fontSize: 16,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 24),

          // Sentinel Orb
          SentinelOrb(
            status: _currentStatus,
            size: 250.0,
            onTap: _onOrbTapped,
            scanProgress: _getScanProgressStream(),
          ),

          const SizedBox(height: 16),

          // Status details
          _buildStatusDetails(),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _buildActionCard(
            title: 'Full Scan',
            subtitle: 'Deep system scan',
            icon: Icons.search,
            color: SentinelTheme.primaryBlue,
            onTap: _startFullScan,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildActionCard(
            title: 'Quarantine',
            subtitle: '${_getQuarantineCount()} items',
            icon: Icons.security,
            color: SentinelColors.statusQuarantine,
            onTap: () => Navigator.pushNamed(context, '/quarantine'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildActionCard(
            title: 'Updates',
            subtitle: 'Check for updates',
            icon: Icons.system_update,
            color: SentinelColors.statusUpdate,
            onTap: _checkForUpdates,
          ),
        ),
      ],
    );
  }

  Widget _buildActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: SentinelTheme.darkSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: SentinelTheme.darkBorder,
            width: 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: color,
              size: 32,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: SentinelTheme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                color: SentinelTheme.textSecondary,
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusDetails() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SentinelTheme.darkSurface.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatusMetric('Last Scan', _getLastScanTime()),
          _buildStatusMetric('Files Scanned', '$_filesScanned'),
          _buildStatusMetric('Threats', '$_threatsDetected'),
        ],
      ),
    );
  }

  Widget _buildStatusMetric(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: SentinelTheme.primaryCyan,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: SentinelTheme.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  String _getStatusTitle() {
    switch (_currentStatus) {
      case SecurityStatus.protected:
        return 'System Protected';
      case SecurityStatus.scanning:
        return 'Scanning System';
      case SecurityStatus.threat:
        return 'Threats Detected';
      case SecurityStatus.quarantine:
        return 'Threats Quarantined';
      case SecurityStatus.update:
        return 'Updates Available';
    }
  }

  String _getStatusSubtitle() {
    switch (_currentStatus) {
      case SecurityStatus.protected:
        return 'Your system is secure and protected.\nReal-time monitoring is active.';
      case SecurityStatus.scanning:
        return 'Scanning your system for threats.\nPlease wait while we analyze files.';
      case SecurityStatus.threat:
        return '$_threatsDetected threat(s) detected.\nReview and take action immediately.';
      case SecurityStatus.quarantine:
        return 'Threats have been safely isolated.\nYour system is now protected.';
      case SecurityStatus.update:
        return 'Security updates are available.\nInstall now to stay protected.';
    }
  }

  String _getLastScanTime() {
    // TODO: Get actual last scan time
    return '2 hours ago';
  }

  int _getQuarantineCount() {
    // TODO: Get actual quarantine count
    return 3;
  }

  Stream<ScanProgress>? _getScanProgressStream() {
    if (_currentStatus == SecurityStatus.scanning) {
      // TODO: Return actual scan progress stream
      return Stream.periodic(const Duration(seconds: 1), (i) {
        return ScanProgress(
          progress: (i % 100) / 100.0,
          threatsDetected: _threatsDetected,
          currentFile: 'example_file_$i.exe',
        );
      }).take(100);
    }
    return null;
  }

  void _onOrbTapped() {
    _logger.info('🔮 Sentinel Orb tapped');

    // Show detailed security information
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: SentinelTheme.darkSurface,
        title: const Text(
          'Sentinel Security Status',
          style: TextStyle(color: SentinelTheme.textPrimary),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Status: ${_getStatusTitle()}',
              style: const TextStyle(color: SentinelTheme.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              'Real-time Protection: ${_realtimeProtection ? "Enabled" : "Disabled"}',
              style: TextStyle(
                color: _realtimeProtection
                  ? SentinelColors.statusProtected
                  : SentinelColors.statusThreat,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Files Scanned: $_filesScanned',
              style: const TextStyle(color: SentinelTheme.textSecondary),
            ),
            const SizedBox(height: 8),
            Text(
              'Threats Detected: $_threatsDetected',
              style: TextStyle(
                color: _threatsDetected > 0
                  ? SentinelColors.statusThreat
                  : SentinelColors.statusProtected,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Close',
              style: TextStyle(color: SentinelTheme.primaryCyan),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleRealtimeProtection() {
    setState(() {
      _realtimeProtection = !_realtimeProtection;
    });

    _logger.info('🛡️ Real-time protection: ${_realtimeProtection ? "enabled" : "disabled"}');

    // TODO: Actually toggle real-time protection service
  }

  void _startQuickScan() {
    _logger.info('🔍 Starting quick scan...');

    setState(() {
      _currentStatus = SecurityStatus.scanning;
    });

    // TODO: Start actual quick scan
    // Simulate scan completion after 10 seconds
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted) {
        setState(() {
          _currentStatus = SecurityStatus.protected;
          _filesScanned += 1250;
        });
      }
    });
  }

  void _startFullScan() {
    _logger.info('🔍 Starting full scan...');

    setState(() {
      _currentStatus = SecurityStatus.scanning;
    });

    Navigator.pushNamed(context, '/scanner');
  }

  void _checkForUpdates() {
    _logger.info('🔄 Checking for updates...');

    // TODO: Check for actual updates
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: SentinelTheme.darkSurface,
        title: const Text(
          'Check for Updates',
          style: TextStyle(color: SentinelTheme.textPrimary),
        ),
        content: const Text(
          'Your Sentinel Security is up to date.',
          style: TextStyle(color: SentinelTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'OK',
              style: TextStyle(color: SentinelTheme.primaryCyan),
            ),
          ),
        ],
      ),
    );
  }
}