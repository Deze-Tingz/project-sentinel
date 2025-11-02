import 'package:flutter/material.dart';

/// Quarantine screen - Manage quarantined threats
class QuarantineScreen extends StatelessWidget {
  const QuarantineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🔒 Quarantine')),
      body: const Center(
        child: Text('Quarantine Screen - Coming Soon'),
      ),
    );
  }
}