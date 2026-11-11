import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';

/// Raw Supabase Auth and RPC calls for owner registration.
///
/// This layer knows nothing about Riverpod or UI. It returns data or throws
/// a [Failure]; the repository maps domain-level business rules on top.
class AuthDatasource {
  AuthDatasource(this._client);

  final SupabaseClient _client;

  /// Underlying Supabase client (used by the repository for table queries).
  sb.SupabaseClient get client => _client.client;

  /// Sends an OTP to [phone] via the configured SMS provider.
  ///
  /// On success the OTP is delivered to the device; the caller then verifies
  /// it with [verifyOtp].
  Future<void> sendOtp(String phone) async {
    try {
      await client.auth.signInWithOTP(
        phone: phone,
        // The auth session is created when the OTP is verified in [verifyOtp].
      );
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message ?? 'Failed to send OTP');
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Verifies the OTP for [phone] and establishes an authenticated session.
  ///
  /// Returns the authenticated user. After this call,
  /// `Supabase.instance.client.auth.currentUser` reflects the session.
  Future<sb.User> verifyOtp(String phone, String otp) async {
    try {
      final response = await client.auth.verifyOTP(
        phone: phone,
        token: otp,
        type: sb.OtpType.sms,
      );
      final user = response.user;
      if (user == null) {
        throw ServerFailure('No user returned after OTP verification');
      }
      return user;
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message ?? 'Invalid or expired OTP');
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Calls the trusted backend RPC `register_owner` to create the owner
  /// profile, library, and membership (status `pending`).
  ///
  /// The RPC derives `user_id` from the verified session (`auth.uid()`) and
  /// never accepts client-supplied `user_id`, `role`, `approval_status`, or
  /// `library_id`.
  Future<Map<String, dynamic>> registerOwner({
    required String libraryName,
    required String ownerFullName,
  }) async {
    try {
      final result = await client.rpc(
        'register_owner',
        params: {
          'p_library_name': libraryName,
          'p_owner_full_name': ownerFullName,
        },
      );
      return Map<String, dynamic>.from(result as Map);
    } on sb.PostgrestException catch (e) {
      throw ServerFailure(e.message ?? 'Registration failed');
    } on sb.AuthException catch (e) {
      throw ServerFailure(e.message ?? 'Session not authenticated');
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
      throw ServerFailure(e.message ?? 'Sign out failed');
    } on Exception catch (e) {
      throw NetworkFailure(e.toString());
    }
  }

  /// Stream of auth state changes; emits on sign in / sign out / token refresh.
  Stream<sb.AuthStateChangeData> get authStateChanges =>
      client.auth.onAuthStateChange;
}
