import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/students/data/student_datasource.dart';
import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_model.dart';

/// Everything the student directory needs, in one load.
class StudentDirectory {
  const StudentDirectory({
    required this.students,
    required this.allocationsByStudent,
  });

  final List<StudentModel> students;
  final Map<String, List<StudentAllocation>> allocationsByStudent;

  static const StudentDirectory empty = StudentDirectory(
    students: [],
    allocationsByStudent: {},
  );
}

/// Business rules for students (Phase 2.5): the picker used by seat
/// allocation, and the management directory (add, edit, search, filter,
/// activate / deactivate, transfer).
class StudentRepository {
  StudentRepository(this._datasource);

  final StudentDatasource _datasource;

  Future<List<StudentModel>> search({
    required String libraryId,
    String query = '',
    bool activeOnly = false,
    int limit = 50,
  }) async {
    _requireLibrary(libraryId);
    return _datasource.search(
      libraryId: libraryId,
      query: query,
      activeOnly: activeOnly,
      limit: limit,
    );
  }

  /// Whole directory: every student of the library plus their allocations, so
  /// search and the batch / seat / status filters can all run locally.
  Future<StudentDirectory> fetchDirectory({
    required String libraryId,
    int limit = 1000,
  }) async {
    _requireLibrary(libraryId);
    final students = await _datasource.search(
      libraryId: libraryId,
      limit: limit,
    );
    final allocations = await _datasource.fetchAllocationsByStudent(libraryId);
    return StudentDirectory(
      students: students,
      allocationsByStudent: allocations,
    );
  }

  Future<StudentModel?> fetchById({
    required String libraryId,
    required String studentId,
  }) {
    _requireLibrary(libraryId);
    if (studentId.isEmpty) {
      throw const ValidationFailure('No student selected.');
    }
    return _datasource.fetchById(
      libraryId: libraryId,
      studentId: studentId,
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
    DateTime? joinedOn,
  }) {
    _requireLibrary(libraryId);
    _validateStudent(fullName, mobile, monthlyFee, feeDueDay);
    return _datasource.create(
      libraryId: libraryId,
      fullName: fullName,
      mobile: mobile,
      guardianMobile: guardianMobile,
      batchId: batchId,
      monthlyFee: monthlyFee,
      feeDueDay: feeDueDay,
      joinedOn: joinedOn,
    );
  }

  Future<void> update({
    required String studentId,
    required String fullName,
    required String mobile,
    String guardianMobile = '',
    String address = '',
    String? batchId,
    double? monthlyFee,
    int? feeDueDay,
    String notes = '',
    DateTime? joinedOn,
  }) {
    if (studentId.isEmpty) {
      throw const ValidationFailure('No student selected.');
    }
    _validateStudent(fullName, mobile, monthlyFee, feeDueDay);
    return _datasource.update(
      studentId: studentId,
      fullName: fullName,
      mobile: mobile,
      guardianMobile: guardianMobile,
      address: address,
      batchId: batchId,
      monthlyFee: monthlyFee,
      feeDueDay: feeDueDay,
      notes: notes,
      joinedOn: joinedOn,
    );
  }

  /// Marks a student inactive. This is never a delete: the record and its
  /// history stay, which is what Phase 3 needs to bill and audit a student who
  /// came back later.
  Future<int> deactivate({
    required String studentId,
    bool releaseSeats = true,
    String reason = '',
  }) {
    if (studentId.isEmpty) {
      throw const ValidationFailure('No student selected.');
    }
    return _datasource.deactivate(
      studentId: studentId,
      releaseSeats: releaseSeats,
      reason: reason,
    );
  }

  Future<void> activate(String studentId) {
    if (studentId.isEmpty) {
      throw const ValidationFailure('No student selected.');
    }
    return _datasource.activate(studentId);
  }

  /// Moves an active seat allocation to another batch and seat.
  Future<void> transferBatch({
    required StudentAllocation allocation,
    required String newBatchId,
    required String newSeatId,
  }) {
    if (newBatchId.isEmpty) {
      throw const ValidationFailure('Choose the batch to transfer to.');
    }
    if (newSeatId.isEmpty) {
      throw const ValidationFailure('Choose the seat to transfer to.');
    }
    if (newBatchId == allocation.batchId && newSeatId == allocation.seatId) {
      throw const ValidationFailure(
        'The student is already on that seat in that batch.',
      );
    }
    return _datasource.transferBatch(
      allocationId: allocation.id,
      newBatchId: newBatchId,
      newSeatId: newSeatId,
    );
  }

  void _requireLibrary(String libraryId) {
    if (libraryId.isEmpty) {
      throw const ServerFailure('No library selected.');
    }
  }

  void _validateStudent(
    String fullName,
    String mobile,
    double? monthlyFee,
    int? feeDueDay,
  ) {
    if (fullName.trim().isEmpty) {
      throw const ValidationFailure('Student name is required.');
    }
    if (mobile.trim().length < 7) {
      throw const ValidationFailure('Enter a valid student mobile number.');
    }
    if (monthlyFee != null && monthlyFee < 0) {
      throw const ValidationFailure('The monthly fee cannot be negative.');
    }
    if (feeDueDay != null && (feeDueDay < 1 || feeDueDay > 28)) {
      throw const ValidationFailure('The due day must be between 1 and 28.');
    }
  }
}
