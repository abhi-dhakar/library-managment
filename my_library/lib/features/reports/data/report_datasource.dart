import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/reports/domain/report_document.dart';

class ReportDatasource {
  ReportDatasource(this._client);
  final SupabaseClient _client;

  Future<ReportDocument> load({
    required String libraryId,
    required ReportKind kind,
    required DateTime from,
    required DateTime to,
    String? batchId,
  }) async {
    final db = _client.client;
    // Every query is both explicitly scoped to the current library and
    // protected by the corresponding Supabase RLS policy.
    final results = await Future.wait<dynamic>([
      (() async => await db
          .from('students')
          .select('id,full_name,mobile,status,batch_id,monthly_fee,fee_due_day,joined_on')
          .eq('library_id', libraryId))(),
      (() async => await db.from('batches').select('id,name').eq('library_id', libraryId))(),
      (() async => await db
          .from('seats')
          .select('id,label,sort_order,is_active,batch_id')
          .eq('library_id', libraryId))(),
      (() async => await db
          .from('seat_allocations')
          .select('id,student_id,seat_id,batch_id,released_at')
          .eq('library_id', libraryId))(),
      (() async => await db
          .from('fee_records')
          .select('id,student_id,fee_type,billing_month,billing_year,amount,fee_date,notes')
          .eq('library_id', libraryId))(),
      (() async => await db
          .from('payments')
          .select('id,student_id,fee_record_id,amount,payment_method,payment_date,notes')
          .eq('library_id', libraryId))(),
    ]);
    List<Map<String, dynamic>> maps(List<dynamic> rows) => rows
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false);
    return ReportBuilder.build(
      kind: kind,
      from: from,
      to: to,
      students: maps(results[0]),
      batches: maps(results[1]),
      seats: maps(results[2]),
      allocations: maps(results[3]),
      fees: maps(results[4]),
      payments: maps(results[5]),
      batchId: batchId,
    );
  }
}
