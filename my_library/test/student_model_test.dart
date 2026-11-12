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
}
