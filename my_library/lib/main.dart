import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'app/app.dart';
import 'app/router/app_router.dart';
import 'app/theme/app_theme.dart';
import 'core/config/app_config.dart';
import 'features/auth/data/auth_datasource.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/supabase_client.dart' as app_supabase;
import 'features/auth/domain/auth_provider.dart';

Future<void> main() async {
  // Ensure Flutter bindings are initialized before any async work.
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // Development normally loads the ignored `.env` file. Production builds
    // may instead provide public Supabase config via --dart-define, so a
    // missing local asset is allowed only for production builds.
    try {
      await dotenv.load(fileName: '.env');
    } on Object {
      if (!AppConfig.isProduction) rethrow;
    }

    // Validate required configuration early so failures are obvious.
    AppConfig.assertConfigured();

    // Initialize the Supabase client with the public anon key only.
    // Never put a service-role / secret key here.
    //
    // `authCallbackUrlHostname` tells supabase_flutter that a `mylibrary://`
    // deep link is the Google OAuth callback, so it completes the session
    // automatically and reports it on `onAuthStateChange`.
    await sb.Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
      authCallbackUrlHostname: AppConfig.authRedirectHost,
    );
  } on Object catch (error) {
    runApp(StartupErrorApp(error: error));
    return;
  }

  runApp(
    // Provide the real auth repository now that Supabase is initialized.
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          AuthRepository(AuthDatasource(app_supabase.SupabaseClient.instance)),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({required this.error, super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Library Manager',
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 64,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Unable to start Library Manager',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 20),
                const Text(
                  'Copy .env.example to .env, fill in the Supabase values, '
                  'then restart the app.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Root widget of the application.
///
/// Listens to auth state changes and refreshes GoRouter so the auth-aware
/// redirect guard re-evaluates which screen to show (login / register /
/// approval-pending / dashboard) whenever the Google session changes.
///
/// Also watches app lifecycle: when the owner returns from the browser without
/// completing Google consent, the "signing in" spinner is dismissed.
class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // The OAuth callback (if any) arrives as a deep link; if the owner
      // cancelled in the browser, drop the pending sign-in state.
      ref.read(authProvider.notifier).onAppResumed();
      ref.read(appRouterProvider).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Refresh the router whenever auth state changes so redirects stay in sync
    // with the session and approval status.
    ref.listen(authProvider, (_, _) {
      ref.read(appRouterProvider).refresh();
    });

    return const App();
  }
}
