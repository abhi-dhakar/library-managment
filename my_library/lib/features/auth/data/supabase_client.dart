import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:my_library/core/config/app_config.dart';

/// Singleton accessor to the configured Supabase client.
///
/// The client is initialized once in `main.dart` via `Supabase.initialize`.
/// This class is a thin convenience layer so features do not import
/// `supabase_flutter` directly and can be mocked for tests if desired.
///
/// Only the public anon key is used — never a service-role / secret key.
class SupabaseClient {
  SupabaseClient._();

  static SupabaseClient? _instance;
  static SupabaseClient get instance => _instance ??= SupabaseClient._();

  /// The underlying Supabase client.
  ///
  /// Throws [StateError] if `Supabase.initialize` has not been called yet
  /// (e.g. before `main` runs).
  sb.SupabaseClient get client {
    final c = sb.Supabase.instance.client;
    if (!c.isInitialized) {
      throw StateError(
        'Supabase client is not initialized. Call Supabase.initialize in main.',
      );
    }
    return c;
  }
}
