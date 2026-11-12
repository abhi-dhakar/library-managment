import 'package:my_library/core/errors/failure_mapper.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';

class FeeDatasource {
  FeeDatasource(this._supabase);
  final SupabaseClient _supabase;

  /// The three RLS-protected reads load one library's students, fees and
  /// payments. Aggregating locally avoids one RPC round-trip per student.
  Future<List<FeeRecord>> fetchLedger(String libraryId, {String? studentId, int? month, int? year}) async {
    try {
      final client = _supabase.client;
      final studentRows = await client.from('students').select('id, full_name').eq('library_id', libraryId);
      final names = {for (final s in studentRows) s['id'] as String: s['full_name'] as String? ?? 'Student'};
      final feeRows = await client.from('fee_records').select().eq('library_id', libraryId);
      final paymentRows = await client.from('payments').select().eq('library_id', libraryId);
      final paymentsByFee = <String, List<Map<String, dynamic>>>{};
      for (final raw in paymentRows) {
        final p = Map<String, dynamic>.from(raw as Map);
        (paymentsByFee[p['fee_record_id'] as String] ??= []).add(p);
      }
      final result = <FeeRecord>[];
      for (final raw in feeRows) {
        final fee = Map<String, dynamic>.from(raw as Map);
        final id = fee['id'] as String;
        final student = fee['student_id'] as String;
        final billingMonth = (fee['billing_month'] as num).toInt();
        final billingYear = (fee['billing_year'] as num).toInt();
        if ((studentId != null && student != studentId) || (month != null && billingMonth != month) || (year != null && billingYear != year)) continue;
        final paymentMaps = paymentsByFee[id] ?? <Map<String, dynamic>>[];
        paymentMaps.sort((a, b) => DateTime.parse(b['payment_date'] as String)
            .compareTo(DateTime.parse(a['payment_date'] as String)));
        final paid = paymentMaps.fold<double>(0, (sum, p) => sum + (p['amount'] as num).toDouble());
        result.add(FeeRecord.fromLedger({...fee, 'paid': paid, 'payments': paymentMaps}, names[student] ?? 'Student'));
      }
      result.sort((a,b) {
        final cycle = b.year.compareTo(a.year);
        if (cycle != 0) return cycle;
        final monthOrder = b.month.compareTo(a.month);
        return monthOrder != 0 ? monthOrder : b.date.compareTo(a.date);
      });
      return result;
    } on Object catch (error) { throw mapSupabaseError(error); }
  }

  Future<FeeOverview> overview(String libraryId) async {
    try { return FeeOverview.fromMap(Map<String,dynamic>.from(await _supabase.client.rpc('fee_overview', params: {'p_library_id': libraryId}) as Map)); }
    on Object catch (error) { throw mapSupabaseError(error); }
  }

  Future<void> create({required String libraryId, required String studentId, required String type, required int month, required int year, required double amount, required DateTime date, required String notes}) async {
    try { await _supabase.client.rpc('create_fee_record', params: {'p_library_id': libraryId, 'p_student_id': studentId, 'p_fee_type': type, 'p_billing_month': month, 'p_billing_year': year, 'p_amount': amount, 'p_fee_date': date.toIso8601String().substring(0,10), 'p_notes': notes}); }
    on Object catch (error) { throw mapSupabaseError(error); }
  }

  Future<void> update({required String id, required String type, required int month, required int year, required double amount, required DateTime date, required String notes}) async {
    try { await _supabase.client.rpc('update_fee_record', params: {'p_fee_record_id': id, 'p_fee_type': type, 'p_billing_month': month, 'p_billing_year': year, 'p_amount': amount, 'p_fee_date': date.toIso8601String().substring(0,10), 'p_notes': notes}); }
    on Object catch (error) { throw mapSupabaseError(error); }
  }

  Future<void> recordPayment({required String libraryId, required String studentId, required String feeId, required double amount, required String method, required DateTime date, required String notes}) async {
    try { await _supabase.client.rpc('record_payment', params: {'p_library_id': libraryId, 'p_student_id': studentId, 'p_fee_record_id': feeId, 'p_amount': amount, 'p_payment_method': method, 'p_payment_date': date.toIso8601String().substring(0,10), 'p_notes': notes}); }
    on Object catch (error) { throw mapSupabaseError(error); }
  }
}
