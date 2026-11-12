import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/seats/data/seat_datasource.dart';
import 'package:my_library/features/seats/data/seat_repository.dart';
import 'package:my_library/features/seats/domain/seat_generation_result.dart';
import 'package:my_library/features/seats/domain/seat_matrix.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';

/// State of the seat matrix: every seat with its active allocations, plus the
/// backend-computed counts.
@immutable
class SeatMatrixState {
  const SeatMatrixState({
    this.matrix = const SeatMatrix(),
    this.isLoading = false,
    this.isSaving = false,
    this.hasLoaded = false,
    this.error,
  });

  final SeatMatrix matrix;
  final bool isLoading;
  final bool isSaving;
  final bool hasLoaded;
  final Failure? error;

  List<SeatModel> get seats => matrix.seats;
  SeatSummary get summary => matrix.summary;

  SeatMatrixState copyWith({
    SeatMatrix? matrix,
    bool? isLoading,
    bool? isSaving,
    bool? hasLoaded,
    Failure? error,
    bool clearError = false,
  }) {
    return SeatMatrixState(
      matrix: matrix ?? this.matrix,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Loads the seat matrix and refreshes it after every successful change, so
/// the grid, the seat list and the dashboard can never show stale allocations.
class SeatMatrixNotifier extends StateNotifier<SeatMatrixState> {
  SeatMatrixNotifier(this._repository, this._libraryId)
    : super(const SeatMatrixState()) {
    load();
  }

  final SeatRepository _repository;
  final String _libraryId;

  Future<void> load() async {
    if (_libraryId.isEmpty) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final matrix = await _repository.fetchMatrix(_libraryId);
      if (!mounted) return;
      state = state.copyWith(
        matrix: matrix,
        isLoading: false,
        hasLoaded: true,
        clearError: true,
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

  Future<bool> createSeat({required String label, String? batchId}) {
    return _run(
      () => _repository.createSeat(
        libraryId: _libraryId,
        label: label,
        batchId: batchId,
      ),
    );
  }

  Future<bool> updateSeat({
    required SeatModel seat,
    required String label,
    required bool isActive,
    String? batchId,
  }) {
    return _run(
      () => _repository.updateSeat(
        seatId: seat.id,
        label: label,
        isActive: isActive,
        batchId: batchId,
      ),
    );
  }

  /// Enables or disables a seat, keeping its current label and batch.
  Future<bool> setActive(SeatModel seat, bool isActive) {
    return updateSeat(
      seat: seat,
      label: seat.label,
      isActive: isActive,
      batchId: seat.batchId,
    );
  }

  /// Bulk generation. Returns null when it failed (see [SeatMatrixState.error]).
  Future<SeatGenerationResult?> generateSeats({
    required int count,
    required String prefix,
    required int startNumber,
    required int padding,
    String? batchId,
  }) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final result = await _repository.generateSeats(
        libraryId: _libraryId,
        count: count,
        prefix: prefix,
        startNumber: startNumber,
        padding: padding,
        batchId: batchId,
      );
      await load();
      if (!mounted) return null;
      state = state.copyWith(isSaving: false);
      return result;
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

  Future<bool> allocate({
    required SeatModel seat,
    required String studentId,
    required String batchId,
    required DateTime startedOn,
  }) {
    return _run(
      () => _repository.allocate(
        libraryId: _libraryId,
        seat: seat,
        studentId: studentId,
        batchId: batchId,
        startedOn: startedOn,
      ),
    );
  }

  Future<bool> release({
    required String allocationId,
    required String reason,
  }) {
    return _run(
      () => _repository.release(allocationId: allocationId, reason: reason),
    );
  }

  Future<bool> transfer({
    required String allocationId,
    required String newSeatId,
  }) {
    return _run(
      () => _repository.transfer(
        allocationId: allocationId,
        newSeatId: newSeatId,
      ),
    );
  }

  /// Runs a write and reloads the matrix so every screen agrees with the
  /// database. Returns false (and stores the error) when it fails.
  Future<bool> _run(Future<void> Function() action) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await action();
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

final seatRepositoryProvider = Provider<SeatRepository>((ref) {
  return SeatRepository(SeatDatasource(ref.watch(supabaseClientProvider)));
});

final seatMatrixProvider =
    StateNotifierProvider<SeatMatrixNotifier, SeatMatrixState>((ref) {
      return SeatMatrixNotifier(
        ref.watch(seatRepositoryProvider),
        ref.watch(currentLibraryIdProvider),
      );
    });
