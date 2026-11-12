import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/library_profile/data/library_profile_datasource.dart';
import 'package:my_library/features/library_profile/data/library_profile_repository.dart';
import 'package:my_library/features/library_profile/domain/library_profile_model.dart';

/// Load/save state of the library profile screen.
@immutable
class LibraryProfileState {
  const LibraryProfileState({
    this.profile,
    this.isLoading = false,
    this.isSaving = false,
    this.error,
  });

  final LibraryProfile? profile;
  final bool isLoading;
  final bool isSaving;
  final Failure? error;

  LibraryProfileState copyWith({
    LibraryProfile? profile,
    bool? isLoading,
    bool? isSaving,
    Failure? error,
    bool clearError = false,
  }) {
    return LibraryProfileState(
      profile: profile ?? this.profile,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class LibraryProfileNotifier extends StateNotifier<LibraryProfileState> {
  LibraryProfileNotifier(this._repository, this._libraryId)
    : super(const LibraryProfileState()) {
    load();
  }

  final LibraryProfileRepository _repository;
  final String _libraryId;

  Future<void> load() async {
    if (_libraryId.isEmpty) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final profile = await _repository.fetch(_libraryId);
      if (!mounted) return;
      state = state.copyWith(profile: profile, isLoading: false);
    } on Failure catch (error) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: error);
    } on Object catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: UnknownFailure(error.toString()),
      );
    }
  }

  /// Returns true when the profile was saved.
  Future<bool> save(LibraryProfile profile) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final saved = await _repository.save(profile);
      if (!mounted) return false;
      state = state.copyWith(profile: saved, isSaving: false);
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

final libraryProfileRepositoryProvider = Provider<LibraryProfileRepository>((
  ref,
) {
  return LibraryProfileRepository(
    LibraryProfileDatasource(ref.watch(supabaseClientProvider)),
  );
});

final libraryProfileProvider =
    StateNotifierProvider<LibraryProfileNotifier, LibraryProfileState>((ref) {
      return LibraryProfileNotifier(
        ref.watch(libraryProfileRepositoryProvider),
        ref.watch(currentLibraryIdProvider),
      );
    });
