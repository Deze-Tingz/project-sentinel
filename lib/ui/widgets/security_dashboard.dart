import 'package:flutter/material.dart';
import '../../core/theme/sentinel_theme.dart';

/// Security Dashboard Widget - Displays key security metrics
class SecurityDashboard extends StatelessWidget {
  final int threatsDetected;
  final int filesScanned;
  final bool realtimeProtection;

  const SecurityDashboard({
    super.key,
    required this.threatsDetected,
    required this.filesScanned,
    required this.realtimeProtection,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SentinelTheme.darkSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SentinelTheme.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Security Dashboard',
            style: TextStyle(
              color: SentinelTheme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  'Files Scanned',
                  '$filesScanned',
                  Icons.search,
                  SentinelTheme.primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  'Threats',
                  '$threatsDetected',
                  Icons.warning,
                  threatsDetected > 0
                    ? SentinelColors.statusThreat
                    : SentinelColors.statusProtected,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SentinelTheme.darkPanel,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  color: SentinelTheme.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}