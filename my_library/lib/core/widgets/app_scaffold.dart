import 'package:flutter/material.dart';

/// Consistent scaffold wrapper for app screens.
///
/// Provides a top app bar with an optional title and leading action, plus a
/// safe-area body with standard page padding. Use this instead of raw
/// [Scaffold] so every screen shares the same layout baseline.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    this.title,
    this.leading,
    this.actions,
    required this.body,
    this.floatingActionButton,
  });

  final String? title;
  final Widget? leading;
  final List<Widget>? actions;
  final Widget body;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: title != null || leading != null || actions != null
          ? AppBar(
              title: title != null ? Text(title!) : null,
              leading: leading,
              actions: actions,
            )
          : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: body,
        ),
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}
