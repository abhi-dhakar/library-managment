import 'package:flutter/material.dart';

/// Design-system color tokens for the owner app.
///
/// Uses Material 3 dynamic color roles so surfaces adapt consistently across
/// light/dark themes and device brightness.
class AppColors {
  AppColors._();

  static const Color _primary = Color(0xFF1F6F8B); // deep teal
  static const Color _primaryContainer = Color(0xFFD7EEF5);
  static const Color _secondary = Color(0xFF5D6D7E);
  static const Color _error = Color(0xFFB3261E);
  static const Color _success = Color(0xFF1E7B4F);
  static const Color _warning = Color(0xFFB45309);
  static const Color _surface = Color(0xFFFAFBFC);
  static const Color _surfaceContainer = Color(0xFFF2F5F7);
  static const Color _surfaceContainerHighest = Color(0xFFE7EBEF);
  static const Color _outline = Color(0xFFC7CFD6);
  static const Color _outlineVariant = Color(0xFFDDDFE2);

  static ColorScheme get lightColorScheme => const ColorScheme.light(
    primary: _primary,
    primaryContainer: _primaryContainer,
    secondary: _secondary,
    error: _error,
    success: _success,
    surface: _surface,
    surfaceContainer: _surfaceContainer,
    surfaceContainerHighest: _surfaceContainerHighest,
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onSurface: Color(0xFF1C252A),
    onSurfaceVariant: Color(0xFF5B646B),
    outline: _outline,
    outlineVariant: _outlineVariant,
    onError: Colors.white,
    onSuccess: Colors.white,
    onWarning: Colors.white,
    brightness: Brightness.light,
  );
}
