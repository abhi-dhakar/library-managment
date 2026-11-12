import 'package:flutter/material.dart';

/// Conversions between the time representations used by the app.
///
/// PostgreSQL `time` columns arrive as strings (`'06:00:00'`), the domain
/// models store **minutes since midnight** (an `int`, easy to compare and to
/// validate), and the UI shows a 12-hour label. Keeping the conversions in one
/// place means a batch time is never parsed twice in two different ways.
class TimeFormat {
  TimeFormat._();

  static const int minutesPerDay = 24 * 60;

  /// Parses `'06:00'`, `'6:00'` or `'06:00:00'` into minutes since midnight.
  ///
  /// Returns null for null, empty or malformed input.
  static int? parseMinutes(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    final parts = trimmed.split(':');
    if (parts.length < 2) return null;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;

    return hour * 60 + minute;
  }

  /// `'HH:MM:SS'` for a PostgreSQL `time` column.
  static String toPostgresTime(int minutes) {
    final normalized = minutes % minutesPerDay;
    return '${twoDigit(normalized ~/ 60)}:${twoDigit(normalized % 60)}:00';
  }

  /// `'06:00 AM'`. Returns an empty string for null.
  static String formatMinutes(int? minutes) {
    if (minutes == null) return '';
    final hour24 = minutes ~/ 60;
    final minute = minutes % 60;
    final period = hour24 < 12 ? 'AM' : 'PM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '${twoDigit(hour12)}:${twoDigit(minute)} $period';
  }

  /// `'06:00 AM - 12:00 PM'`.
  static String formatRange(int? start, int? end) {
    if (start == null || end == null) return 'Not set';
    return '${formatMinutes(start)} - ${formatMinutes(end)}';
  }

  /// `'6h 0m'` — the length of a batch.
  static String formatDuration(int minutes) {
    if (minutes <= 0) return '0m';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (hours == 0) return '${rest}m';
    if (rest == 0) return '${hours}h';
    return '${hours}h ${rest}m';
  }

  static int fromTimeOfDay(TimeOfDay time) => time.hour * 60 + time.minute;

  static TimeOfDay toTimeOfDay(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);

  static String twoDigit(int value) => value.toString().padLeft(2, '0');
}
