import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';

/// Raw Supabase calls for batches (Phase 2.2).
///
/// Row Level Security scopes every call to the caller's own library, and a
/// trigger rejects batches whose time slot overlaps another active batch.
class BatchDatasource {
  BatchDatasource(this._client);

  final SupabaseClient _client;

  static const String _columns =
      'id, library_id, name, start_time, end_time, is_active, capacity, sort_order';

  Future<List<BatchModel>> fetchAll(String libraryId) async {
    try {
      final rows = await _client.client
          .from('batches')
          .select(_columns)
          .eq('library_id', libraryId)
          .order('start_time') as List;
      return rows
          .map<BatchModel>(
            (row) => BatchModel.fromMap(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> create(BatchModel batch) async {
    try {
      await _client.client.from('batches').insert(batch.toInsertMap());
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> update(BatchModel batch) async {
    try {
      await _client.client
          .from('batches')
          .update(batch.toUpdateMap())
          .eq('id', batch.id);
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> delete(String batchId) async {
    try {
      await _client.client.from('batches').delete().eq('id', batchId);
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
