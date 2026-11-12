import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/core/utils/time_format.dart';

void main() {
  group('TimeFormat.parseMinutes', () {
    test('parses the time strings PostgreSQL returns', () {
      expect(TimeFormat.parseMinutes('06:00:00'), 360);
      expect(TimeFormat.parseMinutes('22:00:00'), 1320);
      expect(TimeFormat.parseMinutes('00:00:00'), 0);
      expect(TimeFormat.parseMinutes('23:59:00'), 1439);
    });

    test('parses short forms and tolerates whitespace', () {
      expect(TimeFormat.parseMinutes('6:00'), 360);
      expect(TimeFormat.parseMinutes(' 06:30 '), 390);
    });

    test('rejects malformed or out-of-range values', () {
      expect(TimeFormat.parseMinutes(null), isNull);
      expect(TimeFormat.parseMinutes(''), isNull);
      expect(TimeFormat.parseMinutes('morning'), isNull);
      expect(TimeFormat.parseMinutes('24:00'), isNull);
      expect(TimeFormat.parseMinutes('12:60'), isNull);
    });
  });

  group('TimeFormat.toPostgresTime', () {
    test('zero pads hours and minutes', () {
      expect(TimeFormat.toPostgresTime(360), '06:00:00');
      expect(TimeFormat.toPostgresTime(65), '01:05:00');
      expect(TimeFormat.toPostgresTime(1320), '22:00:00');
    });
  });

  group('TimeFormat labels', () {
    test('formats a 12 hour label', () {
      expect(TimeFormat.formatMinutes(360), '06:00 AM');
      expect(TimeFormat.formatMinutes(720), '12:00 PM');
      expect(TimeFormat.formatMinutes(0), '12:00 AM');
      expect(TimeFormat.formatMinutes(1320), '10:00 PM');
      expect(TimeFormat.formatMinutes(null), '');
    });

    test('formats a batch window', () {
      expect(TimeFormat.formatRange(360, 720), '06:00 AM - 12:00 PM');
      expect(TimeFormat.formatRange(null, 720), 'Not set');
    });

    test('formats a duration', () {
      expect(TimeFormat.formatDuration(360), '6h');
      expect(TimeFormat.formatDuration(90), '1h 30m');
      expect(TimeFormat.formatDuration(45), '45m');
      expect(TimeFormat.formatDuration(0), '0m');
    });
  });

  group('TimeOfDay conversions', () {
    test('round trips through minutes', () {
      const time = TimeOfDay(hour: 14, minute: 30);
      expect(TimeFormat.fromTimeOfDay(time), 870);
      expect(TimeFormat.toTimeOfDay(870), time);
    });
  });
}
