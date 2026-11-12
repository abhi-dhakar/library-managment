import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';

/// Raw Supabase calls for the library profile (Phase 2.1).
///
/// Writes go straight to the `libraries` table; Row Level Security allows them
/// only for an approved owner/staff member of that exact library, so the
/// `library_id` taken from the membership can never be abused.
class LibraryProfileDatasource {
  LibraryProfileDatasource(this._client);

  final SupabaseClient _client;

  static const String _columns =
      'id, name, address, contact_mobile, opening_time, closing_time, '
      'total_seat_capacity, default_monthly_fee, default_fee_due_day, created_at';

  Future<Map<String, dynamic>> fetch(String libraryId) async {
    try {
      final row = await _client.client
          .from('libraries')
          .select(_columns)
          .eq('id', libraryId)
          .maybeSingle();
      if (row == null) {
        throw const ServerFailure(
          'Your library could not be loaded. Please sign out and sign in again.',
        );
      }
      return Map<String, dynamic>.from(row);
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<Map<String, dynamic>> update(
    String libraryId,
    Map<String, dynamic> patch,
  ) async {
    try {
      await _client.client
          .from('libraries')
          .update(patch)
          .eq('id', libraryId);
      // Re-read so the UI shows exactly what the database stored (constraints
      // and triggers may have adjusted the row).
      return await fetch(libraryId);
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
