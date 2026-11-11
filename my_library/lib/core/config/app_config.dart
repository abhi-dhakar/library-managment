import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment configuration for the owner app.
///
/// Values are read from `.env` (development) or from environment variables
/// (production). The public Supabase anon key is safe to ship in the client;
/// a service-role / secret key must never be read here.
class AppConfig {
  AppConfig._();

  /// Whether the app is running in production mode.
  static bool get isProduction => env == 'prod';

  static String get env => dotenv.env['APP_ENV'] ?? 'dev';

  /// Supabase project URL.
  static String get supabaseUrl => dotenv.env['SUPABASE_URL'] ?? '';

  /// Supabase public anon key (client-safe, never a service-role key).
  static String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY'] ?? '';

  /// Deep link Supabase redirects to after the Google consent screen.
  ///
  /// Must be registered twice:
  /// 1. as an allowed redirect URL in Supabase (Authentication → URL
  ///    Configuration → Redirect URLs), and
  /// 2. as an intent filter / URL scheme in the platform projects
  ///    (`AndroidManifest.xml` and `Info.plist`).
  static String get authRedirectUrl =>
      dotenv.env['AUTH_REDIRECT_URL'] ?? 'mylibrary://login-callback';

  /// Host part of [authRedirectUrl] (`login-callback`).
  ///
  /// Passed to `Supabase.initialize` so `supabase_flutter` recognises the
  /// incoming deep link as the OAuth callback and completes the session.
  static String get authRedirectHost {
    try {
      final host = Uri.parse(authRedirectUrl).host;
      return host.isEmpty ? 'login-callback' : host;
    } on FormatException {
      return 'login-callback';
    }
  }

  /// Validate that required configuration is present.
  ///
  /// Call this early in `main` and show a clear error if any required value
  /// is missing, rather than failing with cryptic network errors later.
  static void assertConfigured() {
    final missing = <String>[];
    if (supabaseUrl.isEmpty || supabaseUrl.contains('your-project-ref')) {
      missing.add('SUPABASE_URL');
    }
    if (supabaseAnonKey.isEmpty ||
        supabaseAnonKey.contains('your-project-anon-key')) {
      missing.add('SUPABASE_ANON_KEY');
    }
    if (missing.isNotEmpty) {
      throw ArgumentError(
        'Missing required configuration: ${missing.join(', ')}. '
        'Copy .env.example to .env and fill in your Supabase values.',
      );
    }
  }
}
