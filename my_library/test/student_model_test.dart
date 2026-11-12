import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/students/domain/student_model.dart';

void main() {
  group('StudentModel.fromMap', () {
    test('reads a student row', () {
      final student = StudentModel.fromMap(<String, dynamic>{
        'id': 'student-1',
        'full_name': 'Ram Sharma',
        'mobile': '9876500001',
        'guardian_mobile': '9876500009',
        'address': 'Jaipur',
        'batch_id': 'batch-morning',
        'monthly_fee': 750.5,
        'fee_due_day': 5,
        'status': 'active',
        'joined_on': '2026-11-01',
      });

      expect(student.fullName, 'Ram Sharma');
      expect(student.mobile, '9876500001');
      expect(student.batchId, 'batch-morning');
      expect(student.monthlyFee, 750.5);
      expect(student.isActive, isTrue);
      expect(student.joinedOn?.year, 2026);
    });

    test('an inactive student is reported as inactive, not missing', () {
      final student = StudentModel.fromMap(<String, dynamic>{
        'id': 'student-2',
        'full_name': 'Geeta Verma',
        'mobile': '9876500002',
        'status': 'inactive',
      });
      expect(student.isActive, isFalse);
      expect(student.guardianMobile, '');
      expect(student.monthlyFee, isNull);
    });
  });

  group('StudentModel.toInsertMap', () {
    test('always carries the library id of the caller', () {
      const student = StudentModel(
        id: '',
        fullName: '  Ram Sharma  ',
        mobile: ' 98765 00001 ',
        batchId: 'batch-morning',
        monthlyFee: 800,
      );
      final payload = student.toInsertMap('library-1');

      expect(payload['library_id'], 'library-1');
      expect(payload['full_name'], 'Ram Sharma');
      expect(payload['mobile'], '98765 00001');
      expect(payload['batch_id'], 'batch-morning');
      expect(payload['monthly_fee'], 800);
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('status'), isFalse);
    });
  });

  group('StudentModel deactivation bookkeeping', () {
    test('a deactivated student keeps the date and the reason', () {
      final student = StudentModel.fromMap(<String, dynamic>{
        'id': 'student-3',
        'full_name': 'Anil Kumar',
        'mobile': '9876500003',
        'status': 'inactive',
        'deactivated_at': '2026-11-02T10:15:00+00:00',
        'deactivation_reason': 'Left for exams',
      });

      expect(student.isActive, isFalse);
      expect(student.statusLabel, 'Inactive');
      expect(student.deactivationReason, 'Left for exams');
      expect(student.deactivatedAt?.year, 2026);
      expect(student.departureLabel, contains('Inactive since'));
    });

    test('an active student has no departure recorded', () {
      final student = StudentModel.fromMap(<String, dynamic>{
        'id': 'student-1',
        'full_name': 'Ram Sharma',
        'mobile': '9876500001',
        'status': 'active',
      });

      expect(student.deactivatedAt, isNull);
      expect(student.deactivationReason, '');
      expect(student.departureLabel, 'Active');
    });
  });

  group('StudentModel.toUpdateMap', () {
    test('never carries the id, the library or the status', () {
      final student = StudentModel.fromMap(<String, dynamic>{
        'id': 'student-1',
        'full_name': 'Ram Sharma',
        'mobile': '9876500001',
        'status': 'inactive',
        'address': 'Jaipur',
        'notes': 'Prefers a corner seat',
        'joined_on': '2026-11-01',
      });
      final payload = student.toUpdateMap();

      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('library_id'), isFalse);
      // Status changes go through the activate/deactivate RPCs only.
      expect(payload.containsKey('status'), isFalse);
      expect(payload['address'], 'Jaipur');
      expect(payload['notes'], 'Prefers a corner seat');
      expect(payload['joined_on'], '2026-11-01');
    });

    test('an unset fee and batch are sent as null, not omitted', () {
      const student = StudentModel(
        id: 'student-9',
        fullName: 'Neha',
        mobile: '9876500009',
      );
      final payload = student.toUpdateMap();

      expect(payload.containsKey('monthly_fee'), isTrue);
      expect(payload['monthly_fee'], isNull);
      expect(payload.containsKey('batch_id'), isTrue);
      expect(payload['batch_id'], isNull);
    });
  });

  group('StudentModel.copyWith', () {
    const student = StudentModel(
      id: 'student-1',
      fullName: 'Ram Sharma',
      mobile: '9876500001',
      batchId: 'batch-morning',
      monthlyFee: 750,
      feeDueDay: 5,
      status: 'active',
    );

    test('keeps the id and the fields that were not changed', () {
      final edited = student.copyWith(fullName: 'Ram S. Sharma');

      expect(edited.id, 'student-1');
      expect(edited.fullName, 'Ram S. Sharma');
      expect(edited.mobile, '9876500001');
      expect(edited.monthlyFee, 750);
    });

    test('a null cannot be set by accident, only by a clear flag', () {
      expect(student.copyWith(batchId: null).batchId, 'batch-morning');
      expect(student.copyWith(clearBatch: true).batchId, isNull);
      expect(student.copyWith(clearMonthlyFee: true).monthlyFee, isNull);
      expect(student.copyWith(clearFeeDueDay: true).feeDueDay, isNull);
    });

    test('the deactivation record survives an edit', () {
      final deactivated = StudentModel.fromMap(<String, dynamic>{
        'id': 'student-2',
        'full_name': 'Geeta Verma',
        'mobile': '9876500002',
        'status': 'inactive',
        'deactivated_at': '2026-11-02T10:15:00+00:00',
        'deactivation_reason': 'Left for exams',
      });
      final edited = deactivated.copyWith(address: 'Jaipur');

      expect(edited.deactivatedAt, isNotNull);
      expect(edited.deactivationReason, 'Left for exams');
      expect(edited.address, 'Jaipur');
    });
  });

  group('StudentModel labels', () {
    test('the fee and the due day read as text', () {
      const student = StudentModel(
        id: 'student-1',
        fullName: 'Ram Sharma',
        mobile: '9876500001',
        monthlyFee: 750,
        feeDueDay: 5,
      );

      expect(student.feeLabel, '₹750.00 / month');
      expect(student.dueDayLabel, 'Due on the 5th');
    });

    test('a student with no fee settings says so', () {
      const student = StudentModel(
        id: 'student-1',
        fullName: 'Ram Sharma',
        mobile: '9876500001',
      );

      expect(student.feeLabel, 'Fee not set');
      expect(student.dueDayLabel, 'No due day set');
    });
  });
}
