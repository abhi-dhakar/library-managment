import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Text theme tokens for the owner app.
///
/// Typography uses Google Fonts (no system fonts):
/// - **Sora** for display / headline / title styles — geometric, modern,
///   slightly distinctive so headings feel like a designed product.
/// - **Plus Jakarta Sans** for body / label styles — highly legible at
///   small sizes, friendly and contemporary.
///
/// The `google_fonts` package downloads and caches the font files on first
/// use, so no font binaries need to be bundled in the repo.
class AppTypography {
  AppTypography._();

  /// Display family (headings, titles, app-bar titles).
  static const String displayFamily = 'Sora';

  /// Body family (paragraphs, labels, tab-bar labels, buttons).
  static const String bodyFamily = 'Plus Jakarta Sans';

  static TextTheme get lightTextTheme {
    final display = GoogleFonts.soraTextTheme();
    final body = GoogleFonts.plusJakartaSansTextTheme();

    return TextTheme(
      displayLarge: display.displayLarge?.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.bold,
        height: 1.15,
      ),
      displayMedium: display.displayMedium?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        height: 1.2,
      ),
      displaySmall: display.displaySmall?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        height: 1.25,
      ),
      headlineLarge: display.headlineLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      headlineMedium: display.headlineMedium?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      headlineSmall: display.headlineSmall?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      titleLarge: display.titleLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
      titleMedium: display.titleMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
      titleSmall: display.titleSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
      bodyLarge: body.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
      bodyMedium: body.bodyMedium?.copyWith(fontSize: 14, height: 1.5),
      bodySmall: body.bodySmall?.copyWith(fontSize: 12, height: 1.5),
      labelLarge: body.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
      labelMedium: body.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
      labelSmall: body.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
    );
  }
}
