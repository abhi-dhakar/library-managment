import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/app_config.dart';
import 'features/auth/data/auth_datasource.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/supabase_client.dart';
import 'features/auth/domain/auth_provider.dart';

Future<void> main() async {
  // Ensure Flutter bindings are initialized before any async work.
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables from `.env` (dev) or environment (prod).
  // `.env` is gitignored; `.env.example` documents the required keys.
  await dotenv.load(fileName: '.env');

  // Validate required configuration early so failures are obvious.
  AppConfig.assertConfigured();

  // Initialize the Supabase client with the public anon key only.
  // Never put a service-role / secret key here.
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );

  runApp(
    // Provide the real auth repository now that Supabase is initialized.
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          AuthRepository(
            AuthDatasource(SupabaseClient.instance),
          ),
        ),
      ],
      child: const MyApp(),
    ),
  );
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
    ref.listen(
      Supabase.instance.client.auth.onAuthStateChange,
      (_, __) {
        ref.read(appRouterProvider).refresh();
      },
    );

    return const App();
  }
}
