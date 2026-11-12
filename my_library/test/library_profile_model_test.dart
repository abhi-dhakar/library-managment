import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/library_profile/domain/library_profile_model.dart';

void main() {
  // Column names exactly as selected from `libraries` after
  // 005_phase2_library_profile.sql.
  Map<String, dynamic> row() {
    return <String, dynamic>{
      'id': 'library-1',
      'name': 'Sunrise Study Room',
      'address': '12 Temple Road, Jaipur',
      'contact_mobile': '+919876500001',
      'opening_time': '06:00:00',
      'closing_time': '22:00:00',
      'total_seat_capacity': 40,
      'default_monthly_fee': 750.5,
      'default_fee_due_day': 5,
      'created_at': '2026-11-11T09:30:00+00:00',
    };
  }

  group('LibraryProfile.fromMap', () {
    test('reads the profile columns', () {
      final profile = LibraryProfile.fromMap(row());
      expect(profile.name, 'Sunrise Study Room');
      expect(profile.address, '12 Temple Road, Jaipur');
      expect(profile.contactMobile, '+919876500001');
      expect(profile.openingMinutes, 360);
      expect(profile.closingMinutes, 1320);
      expect(profile.totalSeatCapacity, 40);
      expect(profile.defaultMonthlyFee, 750.5);
      expect(profile.defaultFeeDueDay, 5);
      expect(profile.createdAt?.year, 2026);
    });

    test('reads a library that has not been configured yet', () {
      final profile = LibraryProfile.fromMap(<String, dynamic>{
        'id': 'library-2',
        'name': 'Empty Library',
      });
      expect(profile.address, '');
      expect(profile.openingMinutes, isNull);
      expect(profile.totalSeatCapacity, isNull);
      expect(profile.defaultMonthlyFee, isNull);
      expect(profile.hoursLabel, 'Not set');
      expect(profile.capacityLabel, 'Not set');
      expect(profile.hasOperatingHours, isFalse);
    });

    test('labels the configured values', () {
      final profile = LibraryProfile.fromMap(row());
      expect(profile.hoursLabel, '06:00 AM - 10:00 PM');
      expect(profile.capacityLabel, '40 seats');
      expect(profile.hasOperatingHours, isTrue);
    });
  });

  group('LibraryProfile.toUpdateMap', () {
    test('sends PostgreSQL time values and explicit nulls', () {
      final payload = LibraryProfile.fromMap(row()).toUpdateMap();
      expect(payload['opening_time'], '06:00:00');
      expect(payload['closing_time'], '22:00:00');
      expect(payload['total_seat_capacity'], 40);
      expect(payload['default_monthly_fee'], 750.5);
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('created_at'), isFalse);
    });

    test('clearing a value sends null so the column is emptied', () {
      final cleared = LibraryProfile.fromMap(
        row(),
      ).copyWith(clearCapacity: true, clearClosing: true, clearDueDay: true);
      final payload = cleared.toUpdateMap();
      expect(payload['total_seat_capacity'], isNull);
      expect(payload['closing_time'], isNull);
      expect(payload['default_fee_due_day'], isNull);
      // Untouched values are preserved.
      expect(payload['opening_time'], '06:00:00');
      expect(payload['name'], 'Sunrise Study Room');
    });

    test('trims whitespace before saving', () {
      final edited = LibraryProfile.fromMap(
        row(),
      ).copyWith(name: '  Sunrise  ', address: '  ');
      expect(edited.toUpdateMap()['name'], 'Sunrise');
      expect(edited.toUpdateMap()['address'], '');
    });
  });
}
