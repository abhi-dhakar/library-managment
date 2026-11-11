import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/core/config/app_config.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';
import 'package:my_library/features/auth/presentation/approval_pending_page.dart';
import 'package:my_library/features/auth/presentation/dashboard_placeholder.dart';
import 'package:my_library/features/auth/presentation/login_page.dart';
import 'package:my_library/features/auth/presentation/otp_verification_page.dart';
import 'package:my_library/features/auth/presentation/registration_page.dart';
import 'package:my_library/features/auth/presentation/rejected_page.dart';
import 'package:my_library/features/auth/presentation/suspended_page.dart';

/// Route path constants.
abstract class AppRoutes {
  static const String login = '/login';
  static const String register = '/register';
  static const String verifyOtp = '/verify-otp';
  static const String approvalPending = '/approval-pending';
  static const String rejected = '/rejected';
  static const String suspended = '/suspended';
  static const String dashboard = '/dashboard';
}

/// Provides the configured [GoRouter].
///
/// Auth-aware redirects:
/// - Unauthenticated users are routed to registration/login.
/// - Authenticated users whose membership is `pending`/`rejected`/`suspended`
///   are routed to the corresponding status screen and blocked from the
///   dashboard.
/// - Approved users reach the dashboard.
///
/// The redirect reads the live [authProvider] value (via `ref.read`) and the
/// router is refreshed whenever auth state changes so redirects stay in sync.
final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.login,
    debugLogDiagnostics: AppConfig.env == 'dev',
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final loggedIn = authState.user != null;
      final loggingIn = state.matchedLocation == AppRoutes.login;
      final registering = state.matchedLocation == AppRoutes.register;
      final verifying = state.matchedLocation == AppRoutes.verifyOtp;

      // Configuration must be present before any navigation.
      if (!AppConfig.supabaseUrl.isNotEmpty ||
          !AppConfig.supabaseAnonKey.isNotEmpty) {
        return AppRoutes.login;
      }

      // Unauthenticated users can only reach auth/registration screens.
      if (!loggedIn) {
        if (loggingIn || registering || verifying) return null;
        return AppRoutes.login;
      }

      final user = authState.user!;
      final status = user.approvalStatus;

      // Authenticated users should not land on auth/registration screens.
      if (loggingIn || registering || verifying) {
        return _routeForStatus(status);
      }

      // Route authenticated users based on approval status.
      return _routeForStatus(status);
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (context, state) => const RegistrationPage(),
      ),
      GoRoute(
        path: AppRoutes.verifyOtp,
        name: 'verify-otp',
        builder: (context, state) {
          final isRegistration =
              (state.extra as Map?)?['isRegistration'] ?? false;
          return OtpVerificationPage(
            phone: state.uri.queryParameters['phone'] ?? '',
            isRegistration: isRegistration,
            libraryName: state.uri.queryParameters['library_name'] ?? '',
            ownerName: state.uri.queryParameters['owner_name'] ?? '',
          );
        },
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
  ref.listen(authProvider, (_, __) {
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
