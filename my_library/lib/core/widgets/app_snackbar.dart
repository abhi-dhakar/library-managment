import 'package:flutter/material.dart';

/// Floating snackbars for the result of an action.
///
/// Errors are shown the same way everywhere instead of being swallowed or
/// thrown at the user as a raw exception string.
class AppSnackBar {
  AppSnackBar._();

  static void show(BuildContext context, String message) {
    _show(context, message, isError: false);
  }

  static void showError(BuildContext context, String message) {
    _show(context, message, isError: true);
  }

  static void _show(
    BuildContext context,
    String message, {
    required bool isError,
  }) {
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: TextStyle(
              color: isError ? scheme.onError : scheme.onInverseSurface,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? scheme.error : scheme.inverseSurface,
        ),
      );
  }
}
