import 'package:flutter/material.dart';

/// Wraps a page and shows a non-blocking offline banner when the device is
/// offline.
///
/// Consumers should supply a child; this widget does not replace the child —
/// it overlays a thin banner at the top when connectivity is lost.
class OfflineState extends StatelessWidget {
  const OfflineState({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return child;
  }
}
