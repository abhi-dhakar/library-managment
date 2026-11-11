import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/auth_repository.dart';
import 'package:my_library/features/auth/domain/user_model.dart';

/// Holds the result of loading the current user's membership.
@immutable
class AuthState {
  const AuthState({this.user, this.error, this.isLoading = false});

  final UserModel? user;
  final Failure? error;
  final bool isLoading;

  bool get isAuthenticated => user != null;

  AuthState copyWith({UserModel? user, Failure? error, bool? isLoading}) {
    return AuthState(
      user: user ?? this.user,
      error: error ?? this.error,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// Notifier that owns the signed-in user's profile + membership.
///
/// Exposes registration and sign-out, and notifies listeners when the auth
/// state changes so the router can re-evaluate which screen to show.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repository) : super(const AuthState());

  final AuthRepository _repository;

  /// Verifies an OTP and establishes an authenticated session (sign in).
  /// Does not create any profile or library records.
  Future<void> verifyOtp(String phone, String otp) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _repository.verifyOtp(phone, otp);
      // After a successful sign-in, load the existing membership so the router
      // can redirect by approval status.
      await loadCurrentUser();
    } on Failure catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: UnknownFailure(e.toString()),
      );
    }
  }

  /// Registers a new owner: verify OTP then create the pending
  /// profile/library/membership through the trusted backend RPC.
  Future<void> registerOwner({
    required String libraryName,
    required String ownerFullName,
    required String phone,
    required String otp,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _repository.registerOwner(
        libraryName: libraryName,
        ownerFullName: ownerFullName,
        phone: phone,
        otp: otp,
      );
      state = state.copyWith(user: user, isLoading: false, error: null);
    } on Failure catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: UnknownFailure(e.toString()),
      );
    }
  }

  /// Loads the current user's membership (called on app launch / resume).
  Future<void> loadCurrentUser() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _repository.getCurrentUser();
      state = state.copyWith(user: user, isLoading: false, error: null);
    } on Failure catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: UnknownFailure(e.toString()),
      );
    }
  }

  /// Signs the current user out and resets state.
  Future<void> signOut() async {
    state = state.copyWith(isLoading: true);
    try {
      await _repository.signOut();
      state = const AuthState();
    } on Failure catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: UnknownFailure(e.toString()),
      );
    }
  }

  /// Clears a stored error without changing the user.
  void clearError() {
    state = state.copyWith(error: null);
  }
}

/// Provider for the auth repository.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  throw UnimplementedError(
    'authRepositoryProvider must be overridden with a real AuthRepository '
    'instance in main.dart after Supabase is initialized.',
  );
});

/// Provider for the auth notifier.
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return AuthNotifier(repository);
});
