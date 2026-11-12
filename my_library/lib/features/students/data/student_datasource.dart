import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_model.dart';

/// Raw Supabase calls for students (Phase 2.5).
///
/// Reads are plain selects — RLS keeps every query inside the caller's own
/// library. **Status changes and batch transfers are never written directly**:
/// they go through SECURITY DEFINER RPCs (`deactivate_student`,
/// `activate_student`, `transfer_student_batch`) that re-check library
/// ownership and keep the departure bookkeeping and the allocation history
/// consistent in one transaction. A student is never deleted, only
/// deactivated, so the fee and allocation history survives a departure.
class StudentDatasource {
  StudentDatasource(this._client);

  final SupabaseClient _client;

  static const String _columns =
      'id, full_name, mobile, guardian_mobile, address, batch_id, monthly_fee, '
      'fee_due_day, status, notes, joined_on, deactivated_at, '
      'deactivation_reason';

  static const String _allocationColumns =
      'id, student_id, seat_id, batch_id, started_on, released_at, '
      'release_reason, seats ( label ), batches ( name, start_time, end_time )';

  /// Searches by name or mobile. An empty [query] returns the first page.
  Future<List<StudentModel>> search({
    required String libraryId,
    String query = '',
    bool activeOnly = false,
    int limit = 50,
  }) async {
    try {
      var builder = _client.client
          .from('students')
          .select(_columns)
          .eq('library_id', libraryId);

      if (activeOnly) {
        builder = builder.eq('status', 'active');
      }

      final needle = sanitizeSearch(query);
      if (needle.isNotEmpty) {
        builder = builder.or(
          'full_name.ilike.%$needle%,mobile.ilike.%$needle%',
        );
      }

      final rows = await builder.order('full_name').limit(limit) as List;
      return rows
          .map<StudentModel>(
            (row) => StudentModel.fromMap(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// Loads one student by id. Returns null when it does not exist (or belongs
  /// to another library — RLS hides it, which is the same answer the client
  /// should get).
  Future<StudentModel?> fetchById({
    required String libraryId,
    required String studentId,
  }) async {
    try {
      final rows = await _client.client
          .from('students')
          .select(_columns)
          .eq('library_id', libraryId)
          .eq('id', studentId)
          .maybeSingle();
      if (rows == null) return null;
      return StudentModel.fromMap(Map<String, dynamic>.from(rows as Map));
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// Every allocation of the library, grouped per student id.
  ///
  /// One round trip for the whole directory, so the list can show "which seat
  /// is this student on" and the profile can show the released rows as
  /// history without N queries.
  Future<Map<String, List<StudentAllocation>>> fetchAllocationsByStudent(
    String libraryId,
  ) async {
    try {
      final rows = await _client.client
          .from('seat_allocations')
          .select(_allocationColumns)
          .eq('library_id', libraryId)
          .order('started_on');

      final grouped = <String, List<StudentAllocation>>{};
      for (final row in rows) {
        final allocation = StudentAllocation.fromMap(
          Map<String, dynamic>.from(row as Map),
        );
        grouped
            .putIfAbsent(allocation.studentId, () => <StudentAllocation>[])
            .add(allocation);
      }
      return grouped;
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<StudentModel> create({
    required String libraryId,
    required String fullName,
    required String mobile,
    String guardianMobile = '',
    String batchId = '',
    double? monthlyFee,
    int? feeDueDay,
    DateTime? joinedOn,
  }) async {
    try {
      final student = StudentModel(
        id: '',
        fullName: fullName,
        mobile: mobile,
        guardianMobile: guardianMobile,
        batchId: batchId.isEmpty ? null : batchId,
        monthlyFee: monthlyFee,
        feeDueDay: feeDueDay,
        joinedOn: joinedOn ?? DateTime.now(),
      );
      await _client.client
          .from('students')
          .insert(student.toInsertMap(libraryId));
      // Re-read the created row (the backend normalises the mobile number).
      final created = await search(
        libraryId: libraryId,
        query: mobile,
        limit: 5,
      );
      for (final row in created) {
        if (row.mobile == mobile.replaceAll(' ', '')) return row;
      }
      if (created.isNotEmpty) return created.first;
      throw const ServerFailure(
        'The student was saved but could not be loaded. Please try again.',
      );
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// Saves an edited student. The status is deliberately **not** part of the
  /// payload — activate / deactivate have their own RPCs, which is what keeps
  /// `deactivated_at` and the seat release consistent.
  Future<void> update({
    required String studentId,
    required String fullName,
    required String mobile,
    String guardianMobile = '',
    String address = '',
    String? batchId,
    double? monthlyFee,
    int? feeDueDay,
    String notes = '',
    DateTime? joinedOn,
  }) async {
    try {
      await _client.client
          .from('students')
          .update(<String, dynamic>{
            'full_name': fullName.trim(),
            'mobile': mobile.trim(),
            'guardian_mobile': guardianMobile.trim(),
            'address': address.trim(),
            'batch_id': batchId,
            'monthly_fee': monthlyFee,
            'fee_due_day': feeDueDay,
            'notes': notes.trim(),
            'joined_on': joinedOn?.toIso8601String().split('T').first,
          })
          .eq('id', studentId);
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// Soft-delete: marks the student inactive and (by default) releases their
  /// seats. Returns how many allocations were released. History is kept.
  Future<int> deactivate({
    required String studentId,
    bool releaseSeats = true,
    String reason = '',
  }) async {
    try {
      final result = await _client.client.rpc('deactivate_student', params: {
        'p_student_id': studentId,
        'p_release_seats': releaseSeats,
        'p_reason': reason.trim(),
      });
      final map = result is Map ? Map<String, dynamic>.from(result) : const {};
      return (map['released_allocations'] as num?)?.toInt() ?? 0;
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  Future<void> activate(String studentId) async {
    try {
      await _client.client.rpc(
        'activate_student',
        params: {'p_student_id': studentId},
      );
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// Moves an active allocation to another batch (and seat) atomically.
  Future<void> transferBatch({
    required String allocationId,
    required String newBatchId,
    required String newSeatId,
  }) async {
    try {
      await _client.client.rpc('transfer_student_batch', params: {
        'p_allocation_id': allocationId,
        'p_new_batch_id': newBatchId,
        'p_new_seat_id': newSeatId,
      });
    } on Object catch (error) {
      throw mapSupabaseError(error);
    }
  }

  /// Removes the characters that would break a PostgREST `or` filter.
  static String sanitizeSearch(String query) {
    return query.replaceAll(RegExp(r'[,%()\"\\]'), '').trim();
  }
}
