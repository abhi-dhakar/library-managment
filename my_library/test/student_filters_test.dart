import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_filters.dart';
import 'package:my_library/features/students/domain/student_model.dart';

StudentModel _student({
  required String id,
  required String name,
  required String mobile,
  String status = 'active',
  String? batchId,
}) {
  return StudentModel(
    id: id,
    fullName: name,
    mobile: mobile,
    status: status,
    batchId: batchId,
  );
}

StudentAllocation _allocation({
  required String studentId,
  required String seatId,
  required String seatLabel,
  required String batchId,
  DateTime? releasedAt,
}) {
  return StudentAllocation(
    id: '$studentId-$seatId-$batchId',
    studentId: studentId,
    seatId: seatId,
    seatLabel: seatLabel,
    batchId: batchId,
    batchName: batchId == 'batch-morning' ? 'Morning' : 'Evening',
    releasedAt: releasedAt,
  );
}

void main() {
  final students = <StudentModel>[
    _student(
      id: 's1',
      name: 'Ram Sharma',
      mobile: '9876500001',
      batchId: 'batch-morning',
    ),
    _student(
      id: 's2',
      name: 'Geeta Verma',
      mobile: '9876500002',
      status: 'inactive',
      batchId: 'batch-evening',
    ),
    _student(id: 's3', name: 'Anil Kumar', mobile: '9876500003'),
  ];

  // s1 sits in the morning batch, and also took an evening seat.
  final allocations = <String, List<StudentAllocation>>{
    's1': [
      _allocation(
        studentId: 's1',
        seatId: 'seat-a1',
        seatLabel: 'A-1',
        batchId: 'batch-morning',
      ),
      _allocation(
        studentId: 's1',
        seatId: 'seat-b7',
        seatLabel: 'B-7',
        batchId: 'batch-evening',
        releasedAt: DateTime.utc(2026, 10, 2),
      ),
    ],
    's3': [
      _allocation(
        studentId: 's3',
        seatId: 'seat-a2',
        seatLabel: 'A-2',
        batchId: 'batch-morning',
      ),
    ],
  };

  List<StudentModel> run({
    String query = '',
    String? batchId,
    String? seatId,
    String? status,
  }) {
    return filterStudents(
      students: students,
      allocationsByStudent: allocations,
      query: query,
      batchId: batchId,
      seatId: seatId,
      status: status,
    );
  }

  List<String> ids(List<StudentModel> result) =>
      result.map((student) => student.id).toList();

  group('search', () {
    test('matches any part of the name, ignoring case', () {
      expect(ids(run(query: 'ram')), ['s1']);
      expect(ids(run(query: 'SHARMA')), ['s1']);
      expect(ids(run(query: 'a')), ['s1', 's2', 's3']);
    });

    test('matches a mobile number, with or without separators', () {
      expect(ids(run(query: '9876500002')), ['s2']);
      expect(ids(run(query: '98765 00003')), ['s3']);
      expect(ids(run(query: '5000')), ['s1', 's2', 's3']);
    });

    test('an empty query keeps everything', () {
      expect(run(query: '   ').length, 3);
    });

    test('a term that matches nothing empties the list', () {
      expect(run(query: 'nobody'), isEmpty);
    });
  });

  group('status filter', () {
    test('active only', () {
      expect(ids(run(status: 'active')), ['s1', 's3']);
    });

    test('inactive only', () {
      expect(ids(run(status: 'inactive')), ['s2']);
    });

    test('null shows both', () {
      expect(run(status: null).length, 3);
    });
  });

  group('batch filter', () {
    test('matches the assigned batch', () {
      expect(ids(run(batchId: 'batch-morning')), ['s1', 's3']);
    });

    test(
      'also matches a student holding a seat in the batch, even when their '
      'home batch is another one',
      () {
        expect(ids(run(batchId: 'batch-evening')), ['s2']);
      },
    );

    test('a batch nobody belongs to empties the list', () {
      expect(run(batchId: 'batch-none'), isEmpty);
    });
  });

  group('seat filter', () {
    test('only currently occupied seats match', () {
      expect(ids(run(seatId: 'seat-a1')), ['s1']);
      expect(ids(run(seatId: 'seat-a2')), ['s3']);
    });

    test('a released seat does not match — history is not an occupancy', () {
      expect(run(seatId: 'seat-b7'), isEmpty);
    });
  });

  group('combined filters', () {
    test('query + batch are ANDed', () {
      expect(ids(run(query: 'ram', batchId: 'batch-morning')), ['s1']);
      expect(run(query: 'ram', batchId: 'batch-evening'), isEmpty);
    });

    test('status + seat are ANDed', () {
      expect(ids(run(status: 'active', seatId: 'seat-a1')), ['s1']);
      expect(run(status: 'inactive', seatId: 'seat-a1'), isEmpty);
    });
  });

  group('allocation helpers', () {
    test('activeAllocationsFor drops released rows', () {
      final active = activeAllocationsFor(allocations, 's1');
      expect(active.length, 1);
      expect(active.single.seatLabel, 'A-1');
    });

    test('allocationHistoryFor keeps only released rows', () {
      final history = allocationHistoryFor(allocations, 's1');
      expect(history.length, 1);
      expect(history.single.seatLabel, 'B-7');
    });

    test('a student with no allocations has neither', () {
      expect(activeAllocationsFor(allocations, 's2'), isEmpty);
      expect(allocationHistoryFor(allocations, 's2'), isEmpty);
    });

    test('seatSummary names the seats, or says there is none', () {
      expect(seatSummary(allocations, 's1'), 'A-1');
      expect(seatSummary(allocations, 's2'), 'No seat');
    });

    test('occupiedSeatOptions lists only occupied seats, sorted by label', () {
      final options = occupiedSeatOptions(allocations);
      expect(options.map((option) => option.label), ['A-1', 'A-2']);
    });
  });
}
