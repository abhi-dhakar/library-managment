import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';

void main() {
  // Column names and value formats exactly as PostgREST returns them for the
  // `batches` table created in 006_phase2_batches.sql.
  Map<String, dynamic> morningRow({bool isActive = true, int? capacity}) {
    return <String, dynamic>{
      'id': 'batch-morning',
      'library_id': 'library-1',
      'name': 'Morning',
      'start_time': '06:00:00',
      'end_time': '12:00:00',
      'is_active': isActive,
      'capacity': capacity,
      'sort_order': 360,
    };
  }

  group('BatchModel.fromMap', () {
    test('reads the time slot as minutes since midnight', () {
      final batch = BatchModel.fromMap(morningRow());
      expect(batch.name, 'Morning');
      expect(batch.startMinutes, 360);
      expect(batch.endMinutes, 720);
      expect(batch.isActive, isTrue);
      expect(batch.capacity, isNull);
    });

    test('reads the optional seat limit', () {
      final batch = BatchModel.fromMap(morningRow(capacity: 20));
      expect(batch.capacity, 20);
      expect(batch.capacityLabel, 'Limited to 20 seats');
    });
  });

  group('BatchModel labels', () {
    test('describes the window, the length and the limit', () {
      final batch = BatchModel.fromMap(morningRow());
      expect(batch.timeRangeLabel, '06:00 AM - 12:00 PM');
      expect(batch.durationLabel, '6h');
      expect(batch.capacityLabel, 'No seat limit');
    });

    test('describes an evening window', () {
      final batch = BatchModel.fromMap(<String, dynamic>{
        'id': 'batch-evening',
        'library_id': 'library-1',
        'name': 'Evening',
        'start_time': '14:00:00',
        'end_time': '22:00:00',
        'is_active': true,
        'sort_order': 840,
      });
      expect(batch.timeRangeLabel, '02:00 PM - 10:00 PM');
      expect(batch.durationLabel, '8h');
    });
  });

  group('BatchModel.overlaps', () {
    final morning = BatchModel.fromMap(morningRow());
    final evening = BatchModel.fromMap(<String, dynamic>{
      'id': 'batch-evening',
      'library_id': 'library-1',
      'name': 'Evening',
      'start_time': '14:00:00',
      'end_time': '22:00:00',
      'is_active': true,
    });
    final midday = BatchModel.fromMap(<String, dynamic>{
      'id': 'batch-midday',
      'library_id': 'library-1',
      'name': 'Midday',
      'start_time': '11:00:00',
      'end_time': '15:00:00',
      'is_active': true,
    });
    final backToBack = BatchModel.fromMap(<String, dynamic>{
      'id': 'batch-noon',
      'library_id': 'library-1',
      'name': 'Noon',
      'start_time': '12:00:00',
      'end_time': '14:00:00',
      'is_active': true,
    });

    test('detects an overlapping slot', () {
      expect(morning.overlaps(midday), isTrue);
      expect(midday.overlaps(evening), isTrue);
    });

    test('separate slots do not overlap', () {
      expect(morning.overlaps(evening), isFalse);
    });

    test('touching slots are allowed (one ends when the other starts)', () {
      expect(morning.overlaps(backToBack), isFalse);
      expect(backToBack.overlaps(evening), isFalse);
    });
  });

  group('BatchModel payloads', () {
    test('toInsertMap sends PostgreSQL time values', () {
      final payload = BatchModel.fromMap(morningRow()).toInsertMap();
      expect(payload['library_id'], 'library-1');
      expect(payload['start_time'], '06:00:00');
      expect(payload['end_time'], '12:00:00');
      expect(payload['is_active'], isTrue);
      expect(payload.containsKey('capacity'), isTrue);
    });

    test('toUpdateMap never moves the batch to another library', () {
      final payload = BatchModel.fromMap(morningRow()).toUpdateMap();
      expect(payload.containsKey('library_id'), isFalse);
      expect(payload.containsKey('id'), isFalse);
      expect(payload['name'], 'Morning');
    });

    test('copyWith can deactivate a batch and clear its limit', () {
      final batch = BatchModel.fromMap(morningRow(capacity: 10));
      final updated = batch.copyWith(isActive: false, clearCapacity: true);
      expect(updated.isActive, isFalse);
      expect(updated.capacity, isNull);
      expect(updated.id, batch.id);
      expect(updated.libraryId, batch.libraryId);
    });
  });
}
