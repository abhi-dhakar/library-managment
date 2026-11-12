import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/students/data/student_datasource.dart';
import 'package:my_library/features/students/data/student_repository.dart';
import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_filters.dart';
import 'package:my_library/features/students/domain/student_model.dart';

/// Search results plus the flags the picker sheet needs.
@immutable
class StudentSearchState {
  const StudentSearchState({
    this.students = const [],
    this.query = '',
    this.isLoading = false,
    this.isSaving = false,
    this.hasLoaded = false,
    this.error,
  });

  final List<StudentModel> students;
  final String query;
  final bool isLoading;
  final bool isSaving;
  final bool hasLoaded;
  final Failure? error;

  bool get isEmpty => students.isEmpty;

  StudentSearchState copyWith({
    List<StudentModel>? students,
    String? query,
    bool? isLoading,
    bool? isSaving,
    bool? hasLoaded,
    Failure? error,
    bool clearError = false,
  }) {
    return StudentSearchState(
      students: students ?? this.students,
      query: query ?? this.query,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Loads and searches the students that can be given a seat.
class StudentsNotifier extends StateNotifier<StudentSearchState> {
  StudentsNotifier(this._repository, this._libraryId)
    : super(const StudentSearchState()) {
    // Only active students can be given a seat, so the picker starts there.
    search(activeOnly: true);
  }

  final StudentRepository _repository;
  final String _libraryId;

  Future<void> search({String query = '', bool activeOnly = false}) async {
    if (_libraryId.isEmpty) return;
    state = state.copyWith(query: query, isLoading: true, clearError: true);
    try {
      final students = await _repository.search(
        libraryId: _libraryId,
        query: query,
        activeOnly: activeOnly,
      );
      if (!mounted) return;
      state = state.copyWith(
        students: students,
        isLoading: false,
        hasLoaded: true,
      );
    } on Failure catch (error) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, hasLoaded: true, error: error);
    } on Object catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        hasLoaded: true,
        error: UnknownFailure(error.toString()),
      );
    }
  }

  /// Quick-add from the allocation sheet. Returns the saved student, or null
  /// when it failed (the message is in [StudentSearchState.error]).
  Future<StudentModel?> create({
    required String fullName,
    required String mobile,
    String guardianMobile = '',
    String batchId = '',
    double? monthlyFee,
    int? feeDueDay,
    DateTime? joinedOn,
  }) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final student = await _repository.create(
        libraryId: _libraryId,
        fullName: fullName,
        mobile: mobile,
        guardianMobile: guardianMobile,
        batchId: batchId,
        monthlyFee: monthlyFee,
        feeDueDay: feeDueDay,
        joinedOn: joinedOn,
      );
      await search(query: state.query, activeOnly: true);
      if (!mounted) return null;
      state = state.copyWith(isSaving: false);
      return student;
    } on Failure catch (error) {
      if (!mounted) return null;
      state = state.copyWith(isSaving: false, error: error);
      return null;
    } on Object catch (error) {
      if (!mounted) return null;
      state = state.copyWith(
        isSaving: false,
        error: UnknownFailure(error.toString()),
      );
      return null;
    }
  }
}

/// The whole student directory plus the filters of the students screen
/// (Phase 2.5).
@immutable
class StudentDirectoryState {
  const StudentDirectoryState({
    this.students = const [],
    this.allocationsByStudent = const {},
    this.query = '',
    this.batchFilter,
    this.seatFilter,
    this.statusFilter,
    this.isLoading = false,
    this.isSaving = false,
    this.hasLoaded = false,
    this.error,
  });

  final List<StudentModel> students;
  final Map<String, List<StudentAllocation>> allocationsByStudent;

  /// Matches the name (case-insensitive) or the mobile number.
  final String query;

  /// Batch the student is assigned to, or holds a seat in.
  final String? batchFilter;

  /// Seat the student currently occupies.
  final String? seatFilter;

  /// `'active'` or `'inactive'`; null shows both.
  final String? statusFilter;

  final bool isLoading;
  final bool isSaving;
  final bool hasLoaded;
  final Failure? error;

  bool get isEmpty => students.isEmpty;

  bool get hasFilters =>
      query.trim().isNotEmpty ||
      batchFilter != null ||
      seatFilter != null ||
      statusFilter != null;

  int get activeCount => students.where((student) => student.isActive).length;

  int get inactiveCount => students.length - activeCount;

  /// Students matching the search box and the filters.
  List<StudentModel> get visible {
    return filterStudents(
      students: students,
      allocationsByStudent: allocationsByStudent,
      query: query,
      batchId: batchFilter,
      seatId: seatFilter,
      status: statusFilter,
    );
  }

  List<StudentAllocation> allocationsOf(String studentId) {
    return activeAllocationsFor(allocationsByStudent, studentId);
  }

  List<StudentAllocation> historyOf(String studentId) {
    return allocationHistoryFor(allocationsByStudent, studentId);
  }

  /// The loaded student with this id, or null when the directory does not
  /// contain it (deleted elsewhere, or belonging to another library).
  StudentModel? studentById(String studentId) {
    for (final student in students) {
      if (student.id == studentId) return student;
    }
    return null;
  }

  StudentDirectoryState copyWith({
    List<StudentModel>? students,
    Map<String, List<StudentAllocation>>? allocationsByStudent,
    String? query,
    String? batchFilter,
    bool clearBatchFilter = false,
    String? seatFilter,
    bool clearSeatFilter = false,
    String? statusFilter,
    bool clearStatusFilter = false,
    bool? isLoading,
    bool? isSaving,
    bool? hasLoaded,
    Failure? error,
    bool clearError = false,
  }) {
    return StudentDirectoryState(
      students: students ?? this.students,
      allocationsByStudent: allocationsByStudent ?? this.allocationsByStudent,
      query: query ?? this.query,
      batchFilter: clearBatchFilter ? null : (batchFilter ?? this.batchFilter),
      seatFilter: clearSeatFilter ? null : (seatFilter ?? this.seatFilter),
      statusFilter: clearStatusFilter
          ? null
          : (statusFilter ?? this.statusFilter),
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Student management (Phase 2.5): add, edit, search, filter, activate,
/// deactivate and transfer — always reloading after a write so the list
/// reflects what the database actually accepted.
class StudentDirectoryNotifier extends StateNotifier<StudentDirectoryState> {
  StudentDirectoryNotifier(this._repository, this._libraryId)
    : super(const StudentDirectoryState()) {
    load();
  }

  final StudentRepository _repository;
  final String _libraryId;

  Future<void> load() async {
    if (_libraryId.isEmpty) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final directory = await _repository.fetchDirectory(
        libraryId: _libraryId,
      );
      if (!mounted) return;
      state = state.copyWith(
        students: directory.students,
        allocationsByStudent: directory.allocationsByStudent,
        isLoading: false,
        hasLoaded: true,
      );
    } on Failure catch (error) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, hasLoaded: true, error: error);
    } on Object catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        hasLoaded: true,
        error: UnknownFailure(error.toString()),
      );
    }
  }

  void setQuery(String query) {
    state = state.copyWith(query: query);
  }

  void setBatchFilter(String? batchId) {
    // A seat filter is meaningless once the batch changes.
    state = state.copyWith(
      batchFilter: batchId,
      clearBatchFilter: batchId == null,
      clearSeatFilter: true,
    );
  }

  void setSeatFilter(String? seatId) {
    state = state.copyWith(
      seatFilter: seatId,
      clearSeatFilter: seatId == null,
    );
  }

  void setStatusFilter(String? status) {
    state = state.copyWith(
      statusFilter: status,
      clearStatusFilter: status == null,
    );
  }

  void clearFilters() {
    state = state.copyWith(
      query: '',
      clearBatchFilter: true,
      clearSeatFilter: true,
      clearStatusFilter: true,
    );
  }

  /// Creates a student and reloads. Returns null on failure (the message is in
  /// [StudentDirectoryState.error]).
  Future<StudentModel?> addStudent({
    required String fullName,
    required String mobile,
    String guardianMobile = '',
    String batchId = '',
    double? monthlyFee,
    int? feeDueDay,
    DateTime? joinedOn,
  }) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final student = await _repository.create(
        libraryId: _libraryId,
        fullName: fullName,
        mobile: mobile,
        guardianMobile: guardianMobile,
        batchId: batchId,
        monthlyFee: monthlyFee,
        feeDueDay: feeDueDay,
        joinedOn: joinedOn,
      );
      await load();
      if (!mounted) return null;
      state = state.copyWith(isSaving: false);
      return student;
    } on Failure catch (error) {
      if (!mounted) return null;
      state = state.copyWith(isSaving: false, error: error);
      return null;
    } on Object catch (error) {
      if (!mounted) return null;
      state = state.copyWith(
        isSaving: false,
        error: UnknownFailure(error.toString()),
      );
      return null;
    }
  }

  Future<bool> updateStudent(StudentModel student) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await _repository.update(
        studentId: student.id,
        fullName: student.fullName,
        mobile: student.mobile,
        guardianMobile: student.guardianMobile,
        address: student.address,
        batchId: student.batchId,
        monthlyFee: student.monthlyFee,
        feeDueDay: student.feeDueDay,
        notes: student.notes,
        joinedOn: student.joinedOn,
      );
      await load();
      if (!mounted) return false;
      state = state.copyWith(isSaving: false);
      return true;
    } on Failure catch (error) {
      if (!mounted) return false;
      state = state.copyWith(isSaving: false, error: error);
      return false;
    } on Object catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSaving: false,
        error: UnknownFailure(error.toString()),
      );
      return false;
    }
  }

  /// Marks the student inactive. Returns the number of seats released (0 when
  /// the student had none), or null on failure.
  Future<int?> deactivateStudent({
    required String studentId,
    bool releaseSeats = true,
    String reason = '',
  }) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final released = await _repository.deactivate(
        studentId: studentId,
        releaseSeats: releaseSeats,
        reason: reason,
      );
      await load();
      if (!mounted) return null;
      state = state.copyWith(isSaving: false);
      return released;
    } on Failure catch (error) {
      if (!mounted) return null;
      state = state.copyWith(isSaving: false, error: error);
      return null;
    } on Object catch (error) {
      if (!mounted) return null;
      state = state.copyWith(
        isSaving: false,
        error: UnknownFailure(error.toString()),
      );
      return null;
    }
  }

  Future<bool> activateStudent(String studentId) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await _repository.activate(studentId);
      await load();
      if (!mounted) return false;
      state = state.copyWith(isSaving: false);
      return true;
    } on Failure catch (error) {
      if (!mounted) return false;
      state = state.copyWith(isSaving: false, error: error);
      return false;
    } on Object catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSaving: false,
        error: UnknownFailure(error.toString()),
      );
      return false;
    }
  }

  Future<bool> transferBatch({
    required StudentAllocation allocation,
    required String newBatchId,
    required String newSeatId,
  }) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await _repository.transferBatch(
        allocation: allocation,
        newBatchId: newBatchId,
        newSeatId: newSeatId,
      );
      await load();
      if (!mounted) return false;
      state = state.copyWith(isSaving: false);
      return true;
    } on Failure catch (error) {
      if (!mounted) return false;
      state = state.copyWith(isSaving: false, error: error);
      return false;
    } on Object catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        isSaving: false,
        error: UnknownFailure(error.toString()),
      );
      return false;
    }
  }
}

final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  return StudentRepository(StudentDatasource(ref.watch(supabaseClientProvider)));
});

final studentsProvider =
    StateNotifierProvider<StudentsNotifier, StudentSearchState>((ref) {
      return StudentsNotifier(
        ref.watch(studentRepositoryProvider),
        ref.watch(currentLibraryIdProvider),
      );
    });

/// The management directory. Separate from [studentsProvider] so the seat
/// allocation picker (active students only, short search) is not disturbed by
/// the filters of the students screen.
final studentDirectoryProvider = StateNotifierProvider<
  StudentDirectoryNotifier,
  StudentDirectoryState
>((ref) {
  return StudentDirectoryNotifier(
    ref.watch(studentRepositoryProvider),
    ref.watch(currentLibraryIdProvider),
  );
});
