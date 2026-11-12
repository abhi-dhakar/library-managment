import 'package:flutter/foundation.dart';

import 'package:my_library/core/errors/failure.dart';

/// Shared list-loading state for Phase 2 features (batches, seats, students).
///
/// Keeps the loading / empty / error / saving flags in one place so every list
/// screen handles those states the same way.
@immutable
class AsyncListState<T> {
  const AsyncListState({
    this.items = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.hasLoaded = false,
    this.error,
  });

  final List<T> items;

  /// True while the first (or a manual) load is in flight.
  final bool isLoading;

  /// True while a create/update/delete/allocate call is in flight.
  final bool isSaving;

  /// True once at least one load attempt finished, so the UI can tell "not
  /// loaded yet" apart from "loaded and genuinely empty".
  final bool hasLoaded;

  final Failure? error;

  bool get isEmpty => items.isEmpty;

  AsyncListState<T> copyWith({
    List<T>? items,
    bool? isLoading,
    bool? isSaving,
    bool? hasLoaded,
    Failure? error,
    bool clearError = false,
  }) {
    return AsyncListState<T>(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
