import 'package:flutter/material.dart';

/// Spacing scale for the owner app.
///
/// Use these constants instead of magic numbers so spacing stays consistent
/// across screens and is easy to adjust globally.
class AppSpacing {
  AppSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;

  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;

  static const double buttonHeight = 52.0;
  static const double inputHeight = 52.0;

  /// Uniform padding for page content.
  static EdgeInsets get pagePadding => const EdgeInsets.all(md);

  /// Symmetric horizontal page padding.
  static EdgeInsets get pageHorizontalPadding =>
      const EdgeInsets.symmetric(horizontal: md);
}
