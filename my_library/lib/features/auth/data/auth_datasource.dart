import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';

/// Raw Supabase Auth and RPC calls for owner sign-in and registration.
///
/// This layer knows nothing about Riverpod or UI. It returns data or throws
/// a [Failure]; the repository maps domain-level business rules on top.
///
/// Authentication is **Google OAuth only** (no phone OTP). The Google identity
/// is established by Supabase Auth; the app never handles Google tokens or
/// passwords.
class AuthDatasource {
  AuthDatasource(this._client);

  final SupabaseClient _client;

  /// Underlying Supabase client (used by the repository for table queries).
  sb.SupabaseClient get client => _client.client;

  /// Starts the Google OAuth flow.
  ///
  /// Opens the system browser at Google's consent screen and redirects back to
  /// [redirectTo] (the app's deep link, e.g. `mylibrary://login-callback`).
  /// `supabase_flutter` intercepts that deep link, completes the session and
  /// emits the result on [authStateChanges].
  Future<void> signInWithGoogle({required String redirectTo}) async {
    try {
      await client.auth.signInWithOAuth(
        sb.OAuthProvider.google,
        redirectTo: redirectTo,
        // The system browser (not an in-app webview) is required for Google
        // to accept the OAuth request.
        authScreenLaunchMode: sb.LaunchMode.externalApplication,
      );
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message);
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Calls the trusted backend RPC `register_owner` to create the owner
  /// profile, library, and membership (status `pending`).
  ///
  /// The RPC derives `user_id`, the owner's name, email and avatar from the
  /// verified Google session (`auth.uid()` + `auth.users`), and never accepts
  /// client-supplied `user_id`, `role`, `approval_status`, or `library_id`.
  Future<Map<String, dynamic>> registerOwner({
    required String libraryName,
  }) async {
    try {
      final result = await client.rpc(
        'register_owner',
        params: {
          'p_library_name': libraryName,
        },
      );
      return Map<String, dynamic>.from(result as Map);
    } on sb.PostgrestException catch (e) {
      throw ServerFailure(e.message);
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message);
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Stores the signed-in owner's optional contact mobile number.
  ///
  /// The number is profile data only (sign-in is Google OAuth); the trusted RPC
  /// normalises it and enforces uniqueness.
  Future<void> setContactMobile(String mobile) async {
    try {
      await client.rpc(
        'set_profile_contact_mobile',
        params: {'p_mobile': mobile},
      );
    } on sb.PostgrestException catch (e) {
      throw ServerFailure(e.message);
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message);
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Returns the currently authenticated user, or null if none.
  sb.User? get currentUser => client.auth.currentUser;

  /// Signs the current user out and clears the session.
  Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message);
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Stream of auth state changes; emits on sign in / sign out / token refresh.
  Stream<sb.AuthState> get authStateChanges => client.auth.onAuthStateChange;
}
