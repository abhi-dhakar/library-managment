import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:my_library/core/config/app_config.dart';
import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/auth/data/auth_datasource.dart';
import 'package:my_library/features/auth/domain/user_model.dart';

/// Repository for owner auth and registration business rules.
///
/// Authentication is **Google OAuth** (via Supabase Auth). After sign-in there
/// may or may not be a library membership yet:
///
/// - no membership  → the owner must complete registration (`/register`)
/// - membership     → the app routes by `approval_status`
///
/// Registration is stored by the trusted backend RPC `register_owner`, which
/// derives `user_id` from `auth.uid()`. Client-supplied `user_id`, `role`,
/// `approval_status`, or `library_id` are never trusted.
class AuthRepository {
  AuthRepository(this._datasource);

  final AuthDatasource _datasource;

  /// The deep link Supabase redirects to after the Google consent screen.
  static String get redirectUrl => AppConfig.authRedirectUrl;

  /// Returns the raw Supabase auth user for the current session, if any.
  User? get currentAuthUser => _datasource.currentUser;

  /// Starts Google sign-in. The session completes when the app receives the
  /// OAuth callback deep link, which `supabase_flutter` consumes and reports on
  /// [authStateChanges].
  Future<void> signInWithGoogle() =>
      _datasource.signInWithGoogle(redirectTo: redirectUrl);

  /// Creates the owner's profile, library, and `pending` membership through the
  /// trusted backend RPC. Must be called while signed in with Google.
  ///
  /// The owner's name, email and avatar are taken server-side from the Google
  /// identity in `auth.users`; only the library name (and an optional contact
  /// mobile) come from the client.
  ///
  /// Returns the resulting [UserModel] once registration is stored with
  /// `pending` status.
  Future<UserModel> registerOwner({
    required String libraryName,
    String mobile = '',
  }) async {
    if (_datasource.currentUser == null) {
      throw const ServerFailure(
        'Your session expired. Please sign in with Google again.',
      );
    }

    // Trusted backend RPC creates profile + library + membership as pending.
    // It derives user_id, name, email and avatar from the verified Google
    // session — client data is limited to the library name.
    await _datasource.registerOwner(libraryName: libraryName);

    // Optional contact number — profile data only, never an auth factor.
    if (mobile.trim().isNotEmpty) {
      await _datasource.setContactMobile(mobile.trim());
    }

    final user = await getCurrentUser();
    if (user == null) {
      throw const ServerFailure(
        'Registration was saved but the membership could not be loaded. '
        'Please try signing in again.',
      );
    }
    return user;
  }

  /// Loads the signed-in user's profile + membership from Supabase.
  ///
  /// Returns null when the user is signed in but has not registered a library
  /// yet (the app then sends them to the registration screen).
  ///
  /// Enforced by RLS: the query is scoped to the authenticated user's own row,
  /// so one owner cannot read another's membership.
  Future<UserModel?> getCurrentUser() async {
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
            mobile,
            email,
            avatar_url
          ),
          libraries (
            id,
            name
          )
        ''')
        .eq('user_id', authUser.id)
        .maybeSingle();

    if (response == null) {
      // Authenticated but no membership record yet — the owner still needs to
      // complete registration.
      return null;
    }

    final profile = response['profiles'] as Map?;
    return UserModel.fromMap({
      'id': authUser.id,
      'full_name': profile?['full_name'] ?? '',
      'email': profile?['email'] ?? authUser.email ?? '',
      'mobile': profile?['mobile'] ?? '',
      'avatar_url': profile?['avatar_url'] ?? '',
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
