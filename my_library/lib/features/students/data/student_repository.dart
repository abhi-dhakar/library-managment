import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/students/data/student_datasource.dart';
import 'package:my_library/features/students/domain/student_model.dart';

/// Business rules for the student picker used by seat allocation.
class StudentRepository {
  StudentRepository(this._datasource);

  final StudentDatasource _datasource;

  Future<List<StudentModel>> search({
    required String libraryId,
    String query = '',
    bool activeOnly = false,
    int limit = 50,
  }) async {
    if (libraryId.isEmpty) {
      throw const ServerFailure('No library selected.');
    }
    return _datasource.search(
      libraryId: libraryId,
      query: query,
      activeOnly: activeOnly,
      limit: limit,
    );
  }

  Future<StudentModel> create({
    required String libraryId,
    required String fullName,
    required String mobile,
    String guardianMobile = '',
    String batchId = '',
    double? monthlyFee,
    int? feeDueDay,
  }) {
    if (fullName.trim().isEmpty) {
      throw const ValidationFailure('Student name is required.');
    }
    if (mobile.trim().length < 7) {
      throw const ValidationFailure('Enter a valid student mobile number.');
    }
    return _datasource.create(
      libraryId: libraryId,
      fullName: fullName,
      mobile: mobile,
      guardianMobile: guardianMobile,
      batchId: batchId,
      monthlyFee: monthlyFee,
      feeDueDay: feeDueDay,
    );
  }
}
