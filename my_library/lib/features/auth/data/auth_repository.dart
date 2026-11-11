import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/auth_datasource.dart';
import 'package:my_library/features/auth/domain/user_model.dart';

/// Repository for owner auth and registration business rules.
///
/// Coordinates Supabase Auth (OTP send/verify) with the trusted backend RPC
/// that creates the profile + library + membership. Never trusts
/// client-supplied `user_id`, `role`, `approval_status`, or `library_id`.
class AuthRepository {
  AuthRepository(this._datasource);

  final AuthDatasource _datasource;

  /// Sends an OTP to [phone] via Supabase Auth SMS provider.
  Future<void> sendOtp(String phone) => _datasource.sendOtp(phone);

  /// Verifies the OTP and establishes an authenticated session without
  /// creating any profile or library records. Used for signing in existing
  /// owners.
  Future<User> verifyOtp(String phone, String otp) =>
      _datasource.verifyOtp(phone, otp);

  /// Verifies the OTP, then creates the owner's profile, library, and pending
  /// membership through a trusted backend RPC.
  ///
  /// Returns the [UserModel] once registration is stored with `pending`
  /// status. The authenticated session is established by [verifyOtp] before
  /// the RPC runs, so the RPC derives `user_id` from `auth.uid()`.
  Future<UserModel> registerOwner({
    required String libraryName,
    required String ownerFullName,
    required String phone,
    required String otp,
  }) async {
    // 1. Verify the OTP and establish an authenticated session.
    await _datasource.verifyOtp(phone, otp);

    // 2. Trusted backend RPC creates profile + library + membership as pending.
    //    It derives user_id from auth.uid() — client data is limited to
    //    library_name and owner_full_name only.
    await _datasource.registerOwner(
      libraryName: libraryName,
      ownerFullName: ownerFullName,
    );

    // 3. Load the resulting membership to surface the approval status.
    return getCurrentUser();
  }

  /// Loads the signed-in user's profile + membership from Supabase.
  ///
  /// Enforced by RLS: the query is scoped to the authenticated user's own
  /// row, so one owner cannot read another's membership.
  Future<UserModel> getCurrentUser() async {
    final authUser = _datasource.currentUser;
    if (authUser == null) {
      throw const ServerFailure('No authenticated user');
    }

    // Query the membership joined with profile + library. RLS guarantees the
    // caller only sees their own membership row.
    final response = await _datasource.client
        .from('library_members')
        .select('''
          user_id,
          role,
          approval_status,
          profiles (
            id,
            full_name,
            mobile
          ),
          libraries (
            id,
            name
          )
        ''')
        .eq('user_id', authUser.id)
        .maybeSingle();

    if (response == null) {
      // Authenticated but no membership record — should not happen after a
      // successful registration, but handle gracefully.
      throw const ServerFailure('No library membership found for your account');
    }

    return UserModel.fromMap({
      'id': authUser.id,
      'full_name': (response['profiles'] as Map?)?['full_name'] ?? '',
      'mobile': (response['profiles'] as Map?)?['mobile'] ?? '',
      'library_id': (response['libraries'] as Map?)?['id'] ?? '',
      'library_name': (response['libraries'] as Map?)?['name'] ?? '',
      'role': response['role'] as String? ?? '',
      'approval_status': response['approval_status'] as String? ?? 'pending',
    });
  }

  /// Signs the current user out and clears the session.
  Future<void> signOut() => _datasource.signOut();

  /// Stream of auth state changes for the router to react to sign in / out.
  Stream<AuthState> get authStateChanges => _datasource.authStateChanges;
}
