import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/students/data/student_datasource.dart';
import 'package:my_library/features/students/data/student_repository.dart';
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
