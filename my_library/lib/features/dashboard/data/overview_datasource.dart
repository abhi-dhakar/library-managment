import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/dashboard/domain/library_overview.dart';

/// Raw Supabase call for the dashboard counts (Phase 2.6).
///
/// One RPC, one round trip: the server aggregates seats, students and batches
/// (and re-checks that the caller is an approved member of that library), so
/// the dashboard cannot disagree with what the database holds.
class OverviewDatasource {
  OverviewDatasource(this._client);

  final SupabaseClient _client;

  Future<LibraryOverview> fetchOverview(String libraryId) async {
    try {
      final result = await _client.client.rpc(
        'library_overview',
        params: {'p_library_id': libraryId},
      );
      if (result is! Map) return LibraryOverview.empty;
      return LibraryOverview.fromMap(Map<String, dynamic>.from(result));
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
