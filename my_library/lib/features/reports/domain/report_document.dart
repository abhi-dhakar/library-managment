enum ReportKind {
  students('Student list'),
  studentStatus('Active / inactive students'),
  seatOccupancy('Seat occupancy'),
  batchStudents('Batch-wise students'),
  feeCollection('Fee collection'),
  pendingDues('Pending dues'),
  paymentHistory('Payment history'),
  financialSummary('Date-range financial report');

  const ReportKind(this.label);
  final String label;
}

class ReportDocument {
  const ReportDocument({
    required this.kind,
    required this.from,
    required this.to,
    required this.columns,
    required this.rows,
    this.summary = '',
  });

  final ReportKind kind;
  final DateTime from;
  final DateTime to;
  final List<String> columns;
  final List<List<String>> rows;
  final String summary;

  String get title => kind.label;
  String get periodLabel => kind == ReportKind.seatOccupancy
      ? 'Current snapshot (${_date(DateTime.now())})'
      : '${_date(from)} – ${_date(to)}';

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

/// Pure report shaping logic so date scoping and financial calculations can be
/// tested without a Supabase connection.
class ReportBuilder {
  const ReportBuilder._();

  static ReportDocument build({
    required ReportKind kind,
    required DateTime from,
    required DateTime to,
    required List<Map<String, dynamic>> students,
    required List<Map<String, dynamic>> batches,
    required List<Map<String, dynamic>> seats,
    required List<Map<String, dynamic>> allocations,
    required List<Map<String, dynamic>> fees,
    required List<Map<String, dynamic>> payments,
    String? batchId,
  }) {
    final names = <String, String>{
      for (final row in students)
        (row['id'] ?? '').toString(): (row['full_name'] ?? '').toString(),
    };
    final batchNames = <String, String>{
      for (final row in batches)
        (row['id'] ?? '').toString(): (row['name'] ?? '').toString(),
    };
    final feeById = <String, Map<String, dynamic>>{
      for (final fee in fees) (fee['id'] ?? '').toString(): fee,
    };
    final paidByFee = <String, double>{};
    for (final payment in payments) {
      final id = (payment['fee_record_id'] ?? '').toString();
      paidByFee[id] = (paidByFee[id] ?? 0) + _number(payment['amount']);
    }

    final List<String> headers;
    final List<List<String>> rows;
    var summary = '';

    switch (kind) {
      case ReportKind.students:
      case ReportKind.studentStatus:
        headers = const ['Student', 'Mobile', 'Status', 'Batch', 'Monthly fee', 'Due day', 'Joined on'];
        final filtered = students.where((student) {
          final joined = _date(student['joined_on']);
          if (joined != null && !_inRange(joined, from, to)) return false;
          if (batchId != null && student['batch_id'] != batchId) return false;
          return true;
        }).toList()
          ..sort((a, b) => (a['full_name'] ?? '').toString().compareTo((b['full_name'] ?? '').toString()));
        rows = filtered.map((s) => [
          (s['full_name'] ?? '').toString(),
          (s['mobile'] ?? '').toString(),
          (s['status'] ?? '').toString(),
          batchNames[(s['batch_id'] ?? '').toString()] ?? 'Unassigned',
          _money(s['monthly_fee']),
          s['fee_due_day']?.toString() ?? '',
          (s['joined_on'] ?? '').toString(),
        ]).toList();
        if (kind == ReportKind.studentStatus) {
          summary = 'Active: ${filtered.where((s) => s['status'] == 'active').length}; '
              'inactive: ${filtered.where((s) => s['status'] == 'inactive').length}';
        }
        break;

      case ReportKind.seatOccupancy:
        headers = const ['Seat', 'Status', 'Batch', 'Student(s)'];
        final allocationsBySeat = <String, List<Map<String, dynamic>>>{};
        for (final allocation in allocations.where((a) => a['released_at'] == null)) {
          (allocationsBySeat[(allocation['seat_id'] ?? '').toString()] ??= []).add(allocation);
        }
        final orderedSeats = seats.toList()..sort((a, b) => (a['sort_order'] as num? ?? 0).compareTo(b['sort_order'] as num? ?? 0));
        rows = orderedSeats.map((seat) {
          final seatId = (seat['id'] ?? '').toString();
          final active = allocationsBySeat[seatId] ?? const <Map<String, dynamic>>[];
          final enabled = seat['is_active'] == true;
          final status = !enabled ? 'Disabled' : active.isEmpty ? 'Available' : 'Occupied';
          return [
            (seat['label'] ?? '').toString(), status,
            active.map((a) => batchNames[(a['batch_id'] ?? '').toString()] ?? '').where((v) => v.isNotEmpty).join(', '),
            active.map((a) => names[(a['student_id'] ?? '').toString()] ?? '').where((v) => v.isNotEmpty).join(', '),
          ];
        }).toList();
        summary = 'Seats: ${rows.length}; occupied: ${rows.where((r) => r[1] == 'Occupied').length}; available: ${rows.where((r) => r[1] == 'Available').length}; disabled: ${rows.where((r) => r[1] == 'Disabled').length}';
        break;

      case ReportKind.batchStudents:
        headers = const ['Batch', 'Student', 'Mobile', 'Status', 'Monthly fee'];
        final filtered = students.where((s) {
          if (batchId != null && s['batch_id'] != batchId) return false;
          final joined = _date(s['joined_on']);
          return joined == null || _inRange(joined, from, to);
        }).toList();
        rows = filtered.map((s) => [
          batchNames[(s['batch_id'] ?? '').toString()] ?? 'Unassigned',
          (s['full_name'] ?? '').toString(), (s['mobile'] ?? '').toString(),
          (s['status'] ?? '').toString(), _money(s['monthly_fee']),
        ]).toList();
        rows.sort((a, b) { final batchOrder = a[0].compareTo(b[0]); return batchOrder != 0 ? batchOrder : a[1].compareTo(b[1]); });
        break;

      case ReportKind.feeCollection:
      case ReportKind.paymentHistory:
      case ReportKind.financialSummary:
        final filteredPayments = payments.where((p) {
          final date = _date(p['payment_date']);
          return date != null && _inRange(date, from, to);
        }).toList()..sort((a, b) => (b['payment_date'] ?? '').toString().compareTo((a['payment_date'] ?? '').toString()));
        final total = filteredPayments.fold<double>(0, (sum, p) => sum + _number(p['amount']));
        if (kind == ReportKind.financialSummary) {
          final byMethod = <String, double>{};
          for (final payment in filteredPayments) {
            final method = (payment['payment_method'] ?? 'Unknown').toString();
            byMethod[method] = (byMethod[method] ?? 0) + _number(payment['amount']);
          }
          headers = const ['Payment method', 'Transaction count', 'Collected'];
          rows = byMethod.entries.map((e) => [e.key, '${filteredPayments.where((p) => p['payment_method'] == e.key).length}', _money(e.value)]).toList()
            ..sort((a, b) => a[0].compareTo(b[0]));
          rows.add(['TOTAL', '${filteredPayments.length}', _money(total)]);
          summary = 'Collected ${_money(total)} across ${filteredPayments.length} payment(s)';
        } else {
          headers = const ['Payment date', 'Student', 'Billing cycle', 'Method', 'Amount', 'Notes'];
          rows = filteredPayments.map((p) {
            final fee = feeById[(p['fee_record_id'] ?? '').toString()] ?? const <String, dynamic>{};
            final month = fee['billing_month'];
            final year = fee['billing_year'];
            return [
              (p['payment_date'] ?? '').toString(), names[(p['student_id'] ?? '').toString()] ?? 'Student',
              month == null || year == null ? '' : '$month/$year',
              (p['payment_method'] ?? '').toString(), _money(p['amount']), (p['notes'] ?? '').toString(),
            ];
          }).toList();
          rows.add(['', '', '', 'TOTAL', _money(total), '']);
          summary = 'Collected ${_money(total)}';
        }
        break;

      case ReportKind.pendingDues:
        headers = const ['Student', 'Billing cycle', 'Fee date', 'Total fee', 'Paid', 'Remaining', 'Status'];
        final filteredFees = fees.where((fee) {
          final date = _date(fee['fee_date']);
          if (date == null || !_inRange(date, from, to)) return false;
          if (batchId != null) {
            final student = students.where((s) => s['id'] == fee['student_id']).firstOrNull;
            if (student == null || student['batch_id'] != batchId) return false;
          }
          final amount = _number(fee['amount']);
          return amount - (paidByFee[(fee['id'] ?? '').toString()] ?? 0) > 0;
        }).toList()..sort((a, b) => (b['fee_date'] ?? '').toString().compareTo((a['fee_date'] ?? '').toString()));
        var balance = 0.0;
        rows = filteredFees.map((fee) {
          final amount = _number(fee['amount']);
          final paid = paidByFee[(fee['id'] ?? '').toString()] ?? 0;
          final remaining = amount - paid;
          balance += remaining;
          final month = fee['billing_month'];
          final year = fee['billing_year'];
          return [
            names[(fee['student_id'] ?? '').toString()] ?? 'Student',
            month == null || year == null ? '' : '$month/$year',
            (fee['fee_date'] ?? '').toString(), _money(amount), _money(paid), _money(remaining),
            paid <= 0 ? 'Pending' : 'Partially Paid',
          ];
        }).toList();
        rows.add(['', '', '', '', 'TOTAL', _money(balance), '']);
        summary = 'Outstanding ${_money(balance)}';
        break;
    }

    return ReportDocument(kind: kind, from: from, to: to, columns: headers, rows: rows, summary: summary);
  }

  static DateTime? _date(dynamic value) => value == null ? null : DateTime.tryParse(value.toString());
  static bool _inRange(DateTime date, DateTime from, DateTime to) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(DateTime(from.year, from.month, from.day)) && !day.isAfter(DateTime(to.year, to.month, to.day));
  }
  static double _number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
  static String _money(dynamic value) => _number(value).toStringAsFixed(2);
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
