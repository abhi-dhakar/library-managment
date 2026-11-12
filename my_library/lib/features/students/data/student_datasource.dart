import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/students/domain/student_model.dart';

/// Raw Supabase calls for students.
///
/// Phase 2.3/2.4 need a searchable list (to pick a student for a seat) and a
/// create call (quick add). The full student management screens are Phase 2.5.
/// RLS keeps every query inside the caller's own library.
class StudentDatasource {
  StudentDatasource(this._client);

  final SupabaseClient _client;

  static const String _columns =
      'id, full_name, mobile, guardian_mobile, address, batch_id, monthly_fee, '
      'fee_due_day, status, joined_on';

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

      final rows = await builder.order('full_name').limit(limit);
      return rows
          .map(
            (row) => StudentModel.fromMap(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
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

  /// Removes the characters that would break a PostgREST `or` filter.
  static String sanitizeSearch(String query) {
    return query
        .replaceAll(RegExp(r'[,%()"\\]'), '')
        .trim();
  }
}
