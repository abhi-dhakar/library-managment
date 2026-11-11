import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/core/config/app_config.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';
import 'package:my_library/features/auth/presentation/approval_pending_page.dart';
import 'package:my_library/features/auth/presentation/auth_callback_page.dart';
import 'package:my_library/features/auth/presentation/dashboard_placeholder.dart';
import 'package:my_library/features/auth/presentation/login_page.dart';
import 'package:my_library/features/auth/presentation/registration_page.dart';
import 'package:my_library/features/auth/presentation/rejected_page.dart';
import 'package:my_library/features/auth/presentation/suspended_page.dart';

/// Route path constants.
abstract class AppRoutes {
  static const String login = '/login';
  static const String authCallback = '/auth-callback';
  static const String register = '/register';
  static const String approvalPending = '/approval-pending';
  static const String rejected = '/rejected';
  static const String suspended = '/suspended';
  static const String dashboard = '/dashboard';
}

/// Provides the configured [GoRouter].
///
/// Auth-aware redirects (Google OAuth only):
/// - Signed out → login.
/// - Signed in but membership not loaded yet → auth-callback (spinner).
/// - Signed in with no library membership → registration (onboarding).
/// - Membership `pending`/`rejected`/`suspended` → the matching status screen,
///   blocked from the dashboard.
/// - Approved → dashboard.
///
/// The redirect reads the live [authProvider] value (via `ref.read`) and the
/// router is refreshed whenever auth state changes so redirects stay in sync.
final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.login,
    debugLogDiagnostics: AppConfig.env == 'dev',
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final location = state.matchedLocation;
      final onLogin = location == AppRoutes.login;
      final onCallback = location == AppRoutes.authCallback;
      final onRegister = location == AppRoutes.register;

      // Configuration must be present before any navigation.
      if (AppConfig.supabaseUrl.isEmpty ||
          AppConfig.supabaseAnonKey.isEmpty) {
        return onLogin ? null : AppRoutes.login;
      }

      // Signed out: only the login screen (and the OAuth callback, which is
      // transient while the session is established) are reachable.
      if (!authState.isSignedIn) {
        if (onLogin || onCallback) return null;
        return AppRoutes.login;
      }

      // Signed in, but the membership lookup has not finished yet. Keep the
      // callback spinner up instead of bouncing between screens.
      if (!authState.hasCheckedMembership) {
        return onCallback ? null : AppRoutes.authCallback;
      }

      final user = authState.user;

      // Signed in with Google but no library registered yet → onboarding.
      if (user == null) {
        // If the membership lookup failed (e.g. offline), stay on the callback
        // screen with a retry instead of sending a registered owner to
        // onboarding, where they could create a duplicate library.
        if (authState.error != null) {
          return onCallback ? null : AppRoutes.authCallback;
        }
        return onRegister ? null : AppRoutes.register;
      }

      // Registered: route by approval status; never stay on auth screens.
      // Returning null when already on the target avoids a redirect loop.
      final target = _routeForStatus(user.approvalStatus);
      return target == location ? null : target;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.authCallback,
        name: 'auth-callback',
        builder: (context, state) => const AuthCallbackPage(),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (context, state) => const RegistrationPage(),
      ),
      GoRoute(
        path: AppRoutes.approvalPending,
        name: 'approval-pending',
        builder: (context, state) => const ApprovalPendingPage(),
      ),
      GoRoute(
        path: AppRoutes.rejected,
        name: 'rejected',
        builder: (context, state) => const RejectedPage(),
      ),
      GoRoute(
        path: AppRoutes.suspended,
        name: 'suspended',
        builder: (context, state) => const SuspendedPage(),
      ),
      GoRoute(
        path: AppRoutes.dashboard,
        name: 'dashboard',
        builder: (context, state) => const DashboardPlaceholder(),
      ),
    ],
  );

  // Refresh the router whenever auth state changes so the redirect guard
  // re-evaluates which screen to show.
  ref.listen(authProvider, (_, _) {
    router.refresh();
  });

  return router;
});

/// Returns the route the user should be on given their approval status.
String _routeForStatus(String status) {
  switch (status) {
    case 'approved':
      return AppRoutes.dashboard;
    case 'rejected':
      return AppRoutes.rejected;
    case 'suspended':
      return AppRoutes.suspended;
    case 'pending':
    default:
      return AppRoutes.approvalPending;
  }
}
