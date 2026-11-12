import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment configuration for the owner app.
///
/// Values are read from `.env` (development) or from environment variables
/// (production). The public Supabase anon key is safe to ship in the client;
/// a service-role / secret key must never be read here.
class AppConfig {
  AppConfig._();

  /// Whether the app is running in production mode.
  static const String _buildEnv = String.fromEnvironment('APP_ENV');
  static const String _buildSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _buildSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isProduction => env == 'prod';

  /// Values may be supplied at build time for release, or loaded from `.env`
  /// for local development. Only the public anon/publishable key belongs here.
  static String get env => _buildEnv.isNotEmpty ? _buildEnv : _dotenv('APP_ENV', 'dev');

  static String get supabaseUrl =>
      _buildSupabaseUrl.isNotEmpty ? _buildSupabaseUrl : _dotenv('SUPABASE_URL');

  static String get supabaseAnonKey => _buildSupabaseAnonKey.isNotEmpty
      ? _buildSupabaseAnonKey
      : _dotenv('SUPABASE_ANON_KEY');

  static String _dotenv(String key, [String fallback = '']) {
    try {
      return dotenv.env[key] ?? fallback;
    } on Object {
      return fallback;
    }
  }

  /// Deep link Supabase redirects to after the Google consent screen.
  ///
  /// Must be registered twice:
  /// 1. as an allowed redirect URL in Supabase (Authentication → URL
  ///    Configuration → Redirect URLs), and
  /// 2. as an intent filter / URL scheme in the platform projects
  ///    (`AndroidManifest.xml` and `Info.plist`).
  static String get authRedirectUrl =>
      _dotenv('AUTH_REDIRECT_URL', 'mylibrary://login-callback');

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

  static bool _isPrivilegedKey(String key) {
    final normalized = key.toLowerCase();
    if (normalized.startsWith('sb_secret_') || normalized.contains('service_role')) {
      return true;
    }
    final segments = key.split('.');
    if (segments.length != 3) return false;
    try {
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(segments[1]))));
      return payload is Map && payload['role'] == 'service_role';
    } on Object {
      return false;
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
    if (_isPrivilegedKey(supabaseAnonKey)) {
      throw ArgumentError('SUPABASE_ANON_KEY must be a public anon/publishable key, never a service-role or secret key.');
    }
    if (missing.isNotEmpty) {
      throw ArgumentError(
        'Missing required configuration: ${missing.join(', ')}. '
        'Copy .env.example to .env and fill in your Supabase values.',
      );
    }
  }
}
