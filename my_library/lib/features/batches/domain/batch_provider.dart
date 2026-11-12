import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/state/async_list_state.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/batches/data/batch_datasource.dart';
import 'package:my_library/features/batches/data/batch_repository.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';

/// Loads the library's batches and keeps them in sync after every change.
class BatchesNotifier extends StateNotifier<AsyncListState<BatchModel>> {
  BatchesNotifier(this._repository, this._libraryId)
    : super(const AsyncListState<BatchModel>()) {
    load();
  }

  final BatchRepository _repository;
  final String _libraryId;

  Future<void> load() async {
    if (_libraryId.isEmpty) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final batches = await _repository.fetchAll(_libraryId);
      if (!mounted) return;
      state = state.copyWith(
        items: batches,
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

  Future<bool> create(BatchModel batch) => _run(
    () => _repository.create(batch, existing: state.items),
  );

  Future<bool> update(BatchModel batch) => _run(
    () => _repository.update(batch, existing: state.items),
  );

  /// Activates or deactivates a batch.
  ///
  /// Reactivating a batch can fail when its slot is now taken by another active
  /// batch — the backend rejects it and the message is surfaced.
  Future<bool> setActive(BatchModel batch, bool isActive) => _run(
    () => _repository.update(
      batch.copyWith(isActive: isActive),
      existing: state.items,
    ),
  );

  Future<bool> delete(String batchId) => _run(
    () => _repository.delete(batchId),
  );

  /// Runs a write, then reloads so the list always reflects the database.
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

final batchRepositoryProvider = Provider<BatchRepository>((ref) {
  return BatchRepository(BatchDatasource(ref.watch(supabaseClientProvider)));
});

final batchesProvider =
    StateNotifierProvider<BatchesNotifier, AsyncListState<BatchModel>>((ref) {
      return BatchesNotifier(
        ref.watch(batchRepositoryProvider),
        ref.watch(currentLibraryIdProvider),
      );
    });

/// Batches that can currently receive an allocation.
final activeBatchesProvider = Provider<List<BatchModel>>((ref) {
  return ref
      .watch(batchesProvider)
      .items
      .where((batch) => batch.isActive)
      .toList();
});
