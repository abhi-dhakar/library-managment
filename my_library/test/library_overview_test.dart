import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/dashboard/domain/library_overview.dart';

/// The exact shape `library_overview()` returns (see
/// `supabase/migrations/008_phase2_students_and_dashboard.sql`).
Map<String, dynamic> _payload() => <String, dynamic>{
  'library_id': 'library-1',
  'seats': <String, dynamic>{
    'total': 40,
    'active': 38,
    'disabled': 2,
    'occupied': 30,
    'available': 8,
  },
  'students': <String, dynamic>{'total': 34, 'active': 31, 'inactive': 3},
  'active_allocations': 33,
  'batches': <dynamic>[
    <String, dynamic>{
      'batch_id': 'batch-morning',
      'name': 'Morning',
      'start_time': '06:00:00',
      'end_time': '12:00:00',
      'is_active': true,
      'capacity': 25,
      'active_allocations': 24,
      'assigned_students': 22,
    },
    <String, dynamic>{
      'batch_id': 'batch-evening',
      'name': 'Evening',
      'start_time': '17:00:00',
      'end_time': '22:00:00',
      'is_active': true,
      'capacity': null,
      'active_allocations': 9,
      'assigned_students': 9,
    },
  ],
  'recent_students': <dynamic>[
    <String, dynamic>{
      'id': 'student-3',
      'full_name': 'Anil Kumar',
      'mobile': '9876500003',
      'status': 'active',
      'joined_on': '2026-11-09',
    },
    <String, dynamic>{
      'id': 'student-2',
      'full_name': 'Geeta Verma',
      'mobile': '9876500002',
      'status': 'inactive',
      'joined_on': '2026-10-01',
    },
  ],
};

void main() {
  group('LibraryOverview.fromMap', () {
    test('reads the seat counts', () {
      final overview = LibraryOverview.fromMap(_payload());

      expect(overview.libraryId, 'library-1');
      expect(overview.seats.total, 40);
      expect(overview.seats.active, 38);
      expect(overview.seats.disabled, 2);
      expect(overview.seats.occupied, 30);
      expect(overview.seats.available, 8);
    });

    test('seat counts are per physical seat, so occupied <= active', () {
      final seats = LibraryOverview.fromMap(_payload()).seats;

      expect(seats.occupied + seats.available, seats.active);
      expect(seats.active + seats.disabled, seats.total);
    });

    test('reads the student counts as unique records', () {
      final students = LibraryOverview.fromMap(_payload()).students;

      expect(students.total, 34);
      expect(students.active, 31);
      expect(students.inactive, 3);
      expect(students.active + students.inactive, students.total);
    });

    test(
      'active allocations can exceed the active student count, because a '
      'student may hold a seat in more than one batch',
      () {
        final overview = LibraryOverview.fromMap(_payload());

        expect(overview.activeAllocations, 33);
        expect(overview.students.active, 31);
        expect(overview.activeAllocations, greaterThan(overview.students.active));
      },
    );

    test('reads per-batch counts, including both counting rules', () {
      final batches = LibraryOverview.fromMap(_payload()).batches;

      expect(batches.length, 2);
      expect(batches.first.name, 'Morning');
      expect(batches.first.activeAllocations, 24);
      expect(batches.first.assignedStudents, 22);
      expect(batches.first.capacityLabel, '24 of 25 seats');
      expect(batches.first.timeRangeLabel, '06:00 AM - 12:00 PM');
      expect(batches.last.capacity, isNull);
      expect(batches.last.capacityLabel, 'No seat limit');
    });

    test('reads the recent students block', () {
      final recent = LibraryOverview.fromMap(_payload()).recentStudents;

      expect(recent.length, 2);
      expect(recent.first.fullName, 'Anil Kumar');
      expect(recent.first.isActive, isTrue);
      expect(recent.last.isActive, isFalse);
      expect(recent.first.joinedOn?.year, 2026);
    });

    test('an empty library yields zeros instead of nulls', () {
      const overview = LibraryOverview.empty;

      expect(overview.seats.total, 0);
      expect(overview.students.active, 0);
      expect(overview.activeAllocations, 0);
      expect(overview.batches, isEmpty);
      expect(overview.recentStudents, isEmpty);
    });

    test('missing keys fall back to zeros, not exceptions', () {
      final overview = LibraryOverview.fromMap(<String, dynamic>{});

      expect(overview.libraryId, '');
      expect(overview.seats.total, 0);
      expect(overview.students.total, 0);
      expect(overview.batches, isEmpty);
    });
  });

  group('SeatCounts.occupancy', () {
    test('is a percentage of the enabled seats only', () {
      final overview = LibraryOverview.fromMap(_payload());

      expect(overview.seats.occupancyPercent, 79);
    });

    test('is zero, not a division by zero, when no seat is enabled', () {
      const seats = SeatCounts(total: 2, active: 0, disabled: 2);

      expect(seats.occupancyRatio, 0);
      expect(seats.occupancyPercent, 0);
    });
  });
}
