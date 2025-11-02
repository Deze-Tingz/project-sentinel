import 'package:flutter/material.dart';
import '../../core/theme/sentinel_theme.dart';

/// Threat Alerts Widget - Displays recent security alerts
class ThreatAlerts extends StatelessWidget {
  const ThreatAlerts({super.key});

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
          Row(
            children: [
              const Text(
                'Recent Alerts',
                style: TextStyle(
                  color: SentinelTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  // TODO: Navigate to full alerts view
                },
                child: const Text(
                  'View All',
                  style: TextStyle(color: SentinelTheme.primaryCyan),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildAlertItem(
            'Threat Quarantined',
            'malware.exe detected and isolated',
            Icons.security,
            SentinelColors.statusQuarantine,
            '2 hours ago',
          ),
          _buildAlertItem(
            'System Scan Complete',
            '1,250 files scanned, no threats found',
            Icons.check_circle,
            SentinelColors.statusProtected,
            '4 hours ago',
          ),
          _buildAlertItem(
            'Real-time Protection',
            'Blocked suspicious download',
            Icons.block,
            SentinelColors.statusThreat,
            '1 day ago',
          ),
        ],
      ),
    );
  }

  Widget _buildAlertItem(
    String title,
    String description,
    IconData icon,
    Color color,
    String time,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: SentinelTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  description,
                  style: const TextStyle(
                    color: SentinelTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Text(
            time,
            style: const TextStyle(
              color: SentinelTheme.textTertiary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}