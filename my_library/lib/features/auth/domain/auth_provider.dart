import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/auth_repository.dart';
import 'package:my_library/features/auth/domain/user_model.dart';

/// Holds the result of loading the current user's membership.
@immutable
class AuthState {
  const AuthState({
    this.user,
    this.error,
    this.isLoading = false,
    this.isSigningIn = false,
    this.isSignedIn = false,
    this.hasCheckedMembership = false,
    this.accountEmail = '',
  });

  /// The owner's profile + library membership, once registered.
  ///
  /// Null when signed out, or when signed in with Google but not yet
  /// registered a library.
  final UserModel? user;

  final Failure? error;
  final bool isLoading;

  /// True while the Google OAuth flow is in progress (browser open, waiting
  /// for the callback) or the session is being restored on launch.
  final bool isSigningIn;

  /// True when Supabase Auth holds a session (signed in with Google),
  /// regardless of whether a library membership exists yet.
  final bool isSignedIn;

  /// True once the membership lookup has completed at least once after
  /// sign-in. Used so the router does not bounce a freshly signed-in owner to
  /// registration before the lookup runs.
  final bool hasCheckedMembership;

  /// Email of the signed-in Google account (available before registration).
  final String accountEmail;

  /// True when the owner is signed in and has a library membership.
  bool get isAuthenticated => user != null;

  AuthState copyWith({
    UserModel? user,
    bool clearUser = false,
    Failure? error,
    bool clearError = false,
    bool? isLoading,
    bool? isSigningIn,
    bool? isSignedIn,
    bool? hasCheckedMembership,
    String? accountEmail,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      error: clearError ? null : (error ?? this.error),
      isLoading: isLoading ?? this.isLoading,
      isSigningIn: isSigningIn ?? this.isSigningIn,
      isSignedIn: isSignedIn ?? this.isSignedIn,
      hasCheckedMembership: hasCheckedMembership ?? this.hasCheckedMembership,
      accountEmail: accountEmail ?? this.accountEmail,
    );
  }
}

/// Notifier that owns the signed-in user's profile + membership.
///
/// Sign-in is Google OAuth only. `supabase_flutter` handles the OAuth callback
/// deep link itself and emits the resulting session on `onAuthStateChange`;
/// this notifier listens to that stream, then loads the owner's membership:
///
/// - membership found → the router routes by `approval_status`
/// - no membership    → the owner is sent to registration (onboarding)
/// - signed out       → the login screen
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repository) : super(const AuthState()) {
    _authSubscription = _repository.authStateChanges.listen(_onAuthStateChange);
    _restoreSession();
  }

  final AuthRepository _repository;
  StreamSubscription<sb.AuthState>? _authSubscription;

  /// Restores an existing Supabase session on app launch (the SDK persists the
  /// Google session), so an already signed-in owner skips the login screen.
  Future<void> _restoreSession() async {
    if (_repository.currentAuthUser == null) return;
    state = state.copyWith(
      isSignedIn: true,
      isSigningIn: true,
      accountEmail: _repository.currentAuthUser?.email ?? '',
      clearError: true,
    );
    await loadCurrentUser();
    state = state.copyWith(isSigningIn: false);
  }

  /// Reacts to Supabase auth events (sign in via Google, sign out, refresh).
  void _onAuthStateChange(sb.AuthState data) {
    if (data.session == null) {
      // Signed out (or the session ended): nothing else to show.
      state = const AuthState();
      return;
    }

    final justSignedIn = !state.isSignedIn;
    state = state.copyWith(
      isSignedIn: true,
      accountEmail: _repository.currentAuthUser?.email ?? '',
      clearError: true,
    );

    final shouldLoadMembership = switch (data.event) {
      // A Google sign-in (or a profile change on the auth user) means the
      // membership must be (re)loaded.
      sb.AuthChangeEvent.signedIn || sb.AuthChangeEvent.userUpdated => true,
      // A background token refresh must not re-fetch the membership every hour,
      // but it is the fallback path when no lookup has happened yet.
      _ => !state.hasCheckedMembership,
    };

    if (shouldLoadMembership) {
      if (justSignedIn) {
        state = state.copyWith(isSigningIn: true);
      }
      unawaited(_loadMembershipThenSettle());
    }
  }

  Future<void> _loadMembershipThenSettle() async {
    await loadCurrentUser();
    if (!mounted) return;
    state = state.copyWith(isSigningIn: false);
  }

  /// Starts the Google OAuth flow.
  ///
  /// The browser opens, the owner consents, and the app receives the callback
  /// deep link which completes the session (observed via [authStateChanges]).
  Future<void> signInWithGoogle() async {
    state = state.copyWith(isSigningIn: true, clearError: true);
    try {
      await _repository.signInWithGoogle();
      // isSigningIn stays true until the callback establishes a session or
      // [onAppResumed] clears it (owner closed the browser without consenting).
    } on Failure catch (e) {
      state = state.copyWith(isSigningIn: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isSigningIn: false,
        error: UnknownFailure(e.toString()),
      );
    }
  }

  /// Called when the app returns to the foreground. If the owner left the
  /// browser without completing Google consent, stop showing the spinner.
  void onAppResumed() {
    if (!state.isSigningIn) return;
    if (_repository.currentAuthUser == null) {
      state = state.copyWith(isSigningIn: false);
    }
  }

  /// Creates the pending profile/library/membership for the signed-in Google
  /// account through the trusted backend RPC.
  Future<void> registerOwner({
    required String libraryName,
    String mobile = '',
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _repository.registerOwner(
        libraryName: libraryName,
        mobile: mobile,
      );
      state = state.copyWith(
        user: user,
        isLoading: false,
        isSignedIn: true,
        hasCheckedMembership: true,
        clearError: true,
      );
    } on Failure catch (e) {
      state = state.copyWith(isLoading: false, error: e);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: UnknownFailure(e.toString()),
      );
    }
  }

  /// Loads the current user's membership (called after sign-in, on launch, and
  /// from the "check status again" action).
  ///
  /// A null result means the Google account is signed in but has not registered
  /// a library yet — the router sends them to registration.
  Future<void> loadCurrentUser() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _repository.getCurrentUser();
      state = state.copyWith(
        user: user,
        clearUser: user == null,
        isLoading: false,
        isSignedIn: true,
        hasCheckedMembership: true,
        clearError: true,
      );
    } on Failure catch (e) {
      state = state.copyWith(
        isLoading: false,
        hasCheckedMembership: true,
        error: e,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        hasCheckedMembership: true,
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
    state = state.copyWith(clearError: true);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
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
