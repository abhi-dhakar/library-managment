import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/dashboard/data/overview_datasource.dart';
import 'package:my_library/features/dashboard/domain/library_overview.dart';

/// Dashboard counts plus the flags the dashboard needs.
class OverviewState {
  const OverviewState({
    this.overview = LibraryOverview.empty,
    this.isLoading = false,
    this.hasLoaded = false,
    this.error,
  });

  final LibraryOverview overview;
  final bool isLoading;
  final bool hasLoaded;
  final Failure? error;

  OverviewState copyWith({
    LibraryOverview? overview,
    bool? isLoading,
    bool? hasLoaded,
    Failure? error,
    bool clearError = false,
  }) {
    return OverviewState(
      overview: overview ?? this.overview,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Loads `library_overview()` (Phase 2.6).
class OverviewNotifier extends StateNotifier<OverviewState> {
  OverviewNotifier(this._datasource, this._libraryId)
    : super(const OverviewState()) {
    load();
  }

  final OverviewDatasource _datasource;
  final String _libraryId;

  Future<void> load() async {
    if (_libraryId.isEmpty) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final overview = await _datasource.fetchOverview(_libraryId);
      if (!mounted) return;
      state = state.copyWith(
        overview: overview,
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
}

final overviewDatasourceProvider = Provider<OverviewDatasource>((ref) {
  return OverviewDatasource(ref.watch(supabaseClientProvider));
});

final libraryOverviewProvider =
    StateNotifierProvider<OverviewNotifier, OverviewState>((ref) {
      return OverviewNotifier(
        ref.watch(overviewDatasourceProvider),
        ref.watch(currentLibraryIdProvider),
      );
    });
