import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Small Android bridge for system actions that are not provided by the
/// dependencies already used in this app (WhatsApp handoff, Save As export).
class NativeActions {
  NativeActions._();

  static const MethodChannel _channel =
      MethodChannel('com.example.my_library/phase4');

  static Future<void> openWhatsApp({
    required String phone,
    required String message,
  }) async {
    await _channel.invokeMethod<void>('openWhatsApp', {
      'phone': phone,
      'message': message,
    });
  }

  /// Prompts the owner to choose where to save the generated report.
  /// Returns false when they cancel the system picker.
  static Future<bool> saveReport({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    return await _channel.invokeMethod<bool>('saveReport', {
          'fileName': fileName,
          'mimeType': mimeType,
          'bytes': bytes,
        }) ??
        false;
  }
}
