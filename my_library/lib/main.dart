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
    // Load environment variables from `.env` (dev) or environment (prod).
    // `.env` is gitignored; `.env.example` documents the required keys.
    await dotenv.load(fileName: '.env');

    // Validate required configuration early so failures are obvious.
    AppConfig.assertConfigured();

    // Initialize the Supabase client with the public anon key only.
    // Never put a service-role / secret key here.
    await sb.Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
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
      title: 'my_library',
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
                  'Unable to start my_library',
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
/// Listens to Supabase auth state changes and refreshes GoRouter so the
/// auth-aware redirect guard re-evaluates which screen to show on sign in /
/// sign out / session change.
class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Refresh the router whenever Supabase auth state changes so redirects
    // (login / approval-pending / dashboard) stay in sync with the session.
    ref.listen(authProvider, (_, _) {
      ref.read(appRouterProvider).refresh();
    });

    return const App();
  }
}
