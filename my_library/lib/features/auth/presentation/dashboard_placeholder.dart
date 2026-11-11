import 'package:flutter/material.dart';

/// Temporary dashboard placeholder shown after approval.
///
/// Phase 2+ replaces this with the real owner dashboard (students, seats,
/// batches, fees, reports). Kept minimal so Phase 1 can demonstrate an
/// approved owner entering the app.
class DashboardPlaceholder extends StatelessWidget {
  const DashboardPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: const Center(
        child: Text(
          'Welcome to your library dashboard.\n'
          'Student, seat, batch, and fee features coming in Phase 2.',
        ),
      ),
    );
  }
}
