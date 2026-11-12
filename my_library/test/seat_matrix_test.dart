import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/seats/domain/seat_matrix.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';

import 'fixtures/seat_matrix_fixture.dart';

void main() {
  final SeatMatrix matrix = SeatMatrix.fromMap(
    jsonDecode(seatMatrixJson) as Map<String, dynamic>,
  );

  SeatModel seatByLabel(String label) =>
      matrix.seats.firstWhere((seat) => seat.label == label);

  group('SeatMatrix.fromMap parses the real seat_matrix payload', () {
    test('reads the library id', () {
      expect(matrix.libraryId, 'library-fixture');
    });

    test('reads the backend seat counts', () {
      expect(matrix.summary.totalSeats, 4);
      expect(matrix.summary.activeSeats, 3);
      expect(matrix.summary.disabledSeats, 1);
      expect(matrix.summary.occupiedSeats, 1);
      expect(matrix.summary.availableSeats, 2);
      expect(matrix.summary.activeAllocations, 2);
    });

    test('reads every seat in backend order', () {
      expect(
        matrix.seats.map((seat) => seat.label).toList(),
        <String>['A-1', 'A-2', 'A-3', 'C-1'],
      );
    });

    test('derives seat states from the allocations', () {
      expect(seatByLabel('A-1').status, SeatStatus.occupied);
      expect(seatByLabel('A-2').status, SeatStatus.available);
      expect(seatByLabel('C-1').status, SeatStatus.disabled);
    });

    test('reads both allocations of a shared seat', () {
      final shared = seatByLabel('A-1');
      expect(shared.allocations.length, 2);
      expect(
        shared.allocations.map((allocation) => allocation.studentName),
        <String>['Ram Sharma', 'Geeta Verma'],
      );
      expect(
        shared.allocations.map((allocation) => allocation.batchName),
        <String>['Morning', 'Evening'],
      );
      expect(shared.occupantSummary, 'Ram Sharma, Geeta Verma');
    });

    test('reads the batch window and dates of an allocation', () {
      final allocation = seatByLabel('A-1').allocations.first;
      expect(allocation.id, 'A-1-alloc-1');
      expect(allocation.studentMobile, '9876500001');
      expect(allocation.batchStartMinutes, 360);
      expect(allocation.batchEndMinutes, 720);
      expect(
        allocation.batchLabel,
        'Morning (06:00 AM - 12:00 PM)',
      );
      expect(allocation.startedOn?.year, 2026);
      expect(allocation.startedOn?.month, 11);
      expect(allocation.startedOn?.day, 1);
      expect(allocation.allocatedAt, isNotNull);
      expect(allocation.allocatedByName, 'Fixture Owner');
      expect(allocation.isStudentInactive, isFalse);
    });
  });

  group('SeatModel derived behaviour', () {
    test('a seat with no allocation is available', () {
      expect(seatByLabel('A-2').isFree, isTrue);
      expect(seatByLabel('A-2').allocations, isEmpty);
    });

    test('a disabled seat is never free, even without allocations', () {
      expect(seatByLabel('C-1').isFree, isFalse);
      expect(seatByLabel('C-1').status, SeatStatus.disabled);
    });

    test('allocationFor finds the allocation of one batch', () {
      final shared = seatByLabel('A-1');
      expect(shared.allocationFor('batch-morning')?.studentName, 'Ram Sharma');
      expect(shared.allocationFor('batch-evening')?.studentName, 'Geeta Verma');
      expect(shared.allocationFor('batch-paused'), isNull);
    });

    test('a seat with no restriction allows every batch', () {
      expect(seatByLabel('A-1').allowsBatch('batch-morning'), isTrue);
      expect(seatByLabel('A-1').allowsBatch(null), isTrue);
    });

    test('a restricted seat only allows its own batch', () {
      const restricted = SeatModel(
        id: 'seat-x',
        label: 'B-1',
        isActive: true,
        batchId: 'batch-morning',
        batchName: 'Morning',
      );
      expect(restricted.allowsBatch('batch-morning'), isTrue);
      expect(restricted.allowsBatch('batch-evening'), isFalse);
    });

    test('a disabled seat cannot be allocated', () {
      expect(seatByLabel('C-1').allowsBatch('batch-morning'), isFalse);
    });

    test('filters by state, batch and search term', () {
      expect(
        matrix.seats.where((seat) => seat.matchesStatus(SeatStatus.available)),
        <SeatModel>[seatByLabel('A-2'), seatByLabel('A-3')],
      );
      expect(
        matrix.seats.where((seat) => seat.matchesStatus(null)).length,
        4,
      );
      expect(seatByLabel('A-1').matchesSearch('ram'), isTrue);
      expect(seatByLabel('A-1').matchesSearch('9876500002'), isTrue);
      expect(seatByLabel('A-1').matchesSearch('a-1'), isTrue);
      expect(seatByLabel('A-2').matchesSearch('ram'), isFalse);
      expect(seatByLabel('A-2').matchesSearch('   '), isTrue);
    });
  });

  group('SeatMatrix.summaryFor', () {
    test('recomputes the counts for the visible seats', () {
      final summary = matrix.summaryFor(matrix.seats);
      expect(summary.totalSeats, 4);
      expect(summary.occupiedSeats, 1);
      expect(summary.availableSeats, 2);
      expect(summary.disabledSeats, 1);
      expect(summary.activeAllocations, 2);
      expect(summary.occupancyPercent, 33);
    });

    test('reports zero occupancy when no seat is enabled', () {
      const empty = SeatSummary();
      expect(empty.occupancyPercent, 0);
      expect(matrix.summaryFor(const <SeatModel>[]).totalSeats, 0);
    });
  });
}
