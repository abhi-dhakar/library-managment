import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/seats/domain/seat_generation_result.dart';
import 'package:my_library/features/seats/domain/seat_matrix.dart';

/// Raw Supabase calls for seats and allocations (Phase 2.3 / 2.4).
///
/// Reads use the `seat_matrix` RPC (one round trip: seats + active allocations
/// + counts). Seat rows are written directly — RLS plus triggers validate the
/// library, the label and the configured capacity. **Allocations are never
/// written directly**: allocate / transfer / release are SECURITY DEFINER RPCs
/// that re-check that the seat, the student and the batch all belong to the
/// caller's library and that no booking rule is broken.
class SeatDatasource {
  SeatDatasource(this._client);

  final SupabaseClient _client;

  Future<SeatMatrix> fetchMatrix(String libraryId) async {
    try {
      final result = await _client.client.rpc(
        'seat_matrix',
        params: {'p_library_id': libraryId},
      );
      return SeatMatrix.fromMap(Map<String, dynamic>.from(result as Map));
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> createSeat({
    required String libraryId,
    required String label,
    String? batchId,
  }) async {
    try {
      await _client.client.from('seats').insert(<String, dynamic>{
        'library_id': libraryId,
        'label': label.trim(),
        'batch_id': batchId,
      });
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> updateSeat({
    required String seatId,
    required String label,
    required bool isActive,
    String? batchId,
  }) async {
    try {
      await _client.client
          .from('seats')
          .update(<String, dynamic>{
            'label': label.trim(),
            'is_active': isActive,
            'batch_id': batchId,
          })
          .eq('id', seatId);
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<SeatGenerationResult> generateSeats({
    required String libraryId,
    required int count,
    required String prefix,
    required int startNumber,
    required int padding,
    String? batchId,
  }) async {
    try {
      final result = await _client.client.rpc('generate_seats', params: {
        'p_library_id': libraryId,
        'p_count': count,
        'p_prefix': prefix.trim(),
        'p_start_number': startNumber,
        'p_padding': padding,
        'p_batch_id': batchId,
      });
      return SeatGenerationResult.fromMap(
        Map<String, dynamic>.from(result as Map),
      );
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> allocate({
    required String libraryId,
    required String seatId,
    required String studentId,
    required String batchId,
    required String startedOn,
  }) async {
    try {
      await _client.client.rpc('allocate_seat', params: {
        'p_library_id': libraryId,
        'p_seat_id': seatId,
        'p_student_id': studentId,
        'p_batch_id': batchId,
        'p_started_on': startedOn,
      });
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> release({
    required String allocationId,
    required String reason,
  }) async {
    try {
      await _client.client.rpc(
        'release_seat',
        params: {'p_allocation_id': allocationId, 'p_reason': reason.trim()},
      );
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> transfer({
    required String allocationId,
    required String newSeatId,
  }) async {
    try {
      await _client.client.rpc(
        'transfer_seat',
        params: {
          'p_allocation_id': allocationId,
          'p_new_seat_id': newSeatId,
        },
      );
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
