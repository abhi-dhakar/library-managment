import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/reports/domain/report_document.dart';
import 'package:my_library/features/reports/domain/report_exporter.dart';

void main() {
  final from = DateTime(2026, 11, 1);
  final to = DateTime(2026, 11, 30);

  test('pending report calculates paid and remaining inside selected filters', () {
    final report = ReportBuilder.build(
      kind: ReportKind.pendingDues,
      from: from,
      to: to,
      students: const [
        {'id': 's1', 'full_name': 'Anita', 'batch_id': 'b1'},
        {'id': 's2', 'full_name': 'Outside batch', 'batch_id': 'b2'},
      ],
      batches: const [
        {'id': 'b1', 'name': 'Morning'},
        {'id': 'b2', 'name': 'Evening'},
      ],
      seats: const [],
      allocations: const [],
      fees: const [
        {'id': 'f1', 'student_id': 's1', 'billing_month': 11, 'billing_year': 2026, 'amount': 1000, 'fee_date': '2026-11-05'},
        {'id': 'f2', 'student_id': 's2', 'billing_month': 11, 'billing_year': 2026, 'amount': 500, 'fee_date': '2026-11-05'},
        {'id': 'f3', 'student_id': 's1', 'billing_month': 10, 'billing_year': 2026, 'amount': 300, 'fee_date': '2026-10-05'},
      ],
      payments: const [
        {'fee_record_id': 'f1', 'amount': 250, 'payment_date': '2026-11-12'},
        {'fee_record_id': 'f1', 'amount': 100, 'payment_date': '2026-11-14'},
      ],
      batchId: 'b1',
    );

    expect(report.rows, hasLength(2)); // One matching fee and its total row.
    expect(report.rows.first, ['Anita', '11/2026', '2026-11-05', '1000.00', '350.00', '650.00', 'Partially Paid']);
    expect(report.rows.last[5], '650.00');
    expect(report.summary, 'Outstanding 650.00');
  });

  test('payment history honors inclusive date range and payment method totals', () {
    const students = [{'id': 's1', 'full_name': 'A'}];
    const payments = [
      {'id': 'p1', 'student_id': 's1', 'amount': 75, 'payment_method': 'Cash', 'payment_date': '2026-11-01'},
      {'id': 'p2', 'student_id': 's1', 'amount': 125, 'payment_method': 'UPI', 'payment_date': '2026-12-01'},
    ];
    ReportDocument build(ReportKind kind) => ReportBuilder.build(
      kind: kind,
      from: from,
      to: to,
      students: students,
      batches: const [],
      seats: const [],
      allocations: const [],
      fees: const [],
      payments: payments,
    );
    final details = build(ReportKind.paymentHistory);
    expect(details.rows, hasLength(2)); // matching payment and total
    expect(details.rows.first[4], '75.00');
    final summary = build(ReportKind.financialSummary);
    expect(summary.rows, [ ['Cash', '1', '75.00'], ['TOTAL', '1', '75.00'] ]);
  });

  test('batch report applies both batch and inclusive join-date filters', () {
    final report = ReportBuilder.build(
      kind: ReportKind.batchStudents,
      from: from,
      to: to,
      students: const [
        {'id': 's1', 'full_name': 'In range', 'mobile': '1', 'status': 'active', 'batch_id': 'b1', 'joined_on': '2026-11-01'},
        {'id': 's2', 'full_name': 'Other batch', 'mobile': '2', 'status': 'active', 'batch_id': 'b2', 'joined_on': '2026-11-02'},
        {'id': 's3', 'full_name': 'Outside range', 'mobile': '3', 'status': 'active', 'batch_id': 'b1', 'joined_on': '2026-10-31'},
      ],
      batches: const [{'id': 'b1', 'name': 'Morning'}, {'id': 'b2', 'name': 'Evening'}],
      seats: const [],
      allocations: const [],
      fees: const [],
      payments: const [],
      batchId: 'b1',
    );
    expect(report.rows, [['Morning', 'In range', '1', 'active', '0.00']]);
  });

  test('seat occupancy is derived from active allocations, not stored status', () {
    final report = ReportBuilder.build(
      kind: ReportKind.seatOccupancy,
      from: from,
      to: to,
      students: const [{'id': 's1', 'full_name': 'A'}],
      batches: const [{'id': 'b1', 'name': 'Morning'}],
      seats: const [
        {'id': 'seat1', 'label': 'A-1', 'sort_order': 1, 'is_active': true},
        {'id': 'seat2', 'label': 'A-2', 'sort_order': 2, 'is_active': false},
      ],
      allocations: const [
        {'seat_id': 'seat1', 'student_id': 's1', 'batch_id': 'b1', 'released_at': null},
      ],
      fees: const [],
      payments: const [],
    );
    expect(report.rows[0], ['A-1', 'Occupied', 'Morning', 'A']);
    expect(report.rows[1][1], 'Disabled');
  });

  test('CSV quotes values and blocks spreadsheet formula injection', () {
    final report = ReportDocument(
      kind: ReportKind.students,
      from: from,
      to: to,
      columns: const ['Name', 'Notes'],
      rows: const [['=HYPERLINK("x")', 'line, with "quotes"']],
    );
    final csv = utf8.decode(ReportExporter.csv(report));
    expect(csv, contains("'=HYPERLINK(\"\"x\"\")"));
    expect(csv, contains('"line, with ""quotes"""'));
  });

  test('PDF exporter creates a multi-page PDF structure', () {
    final report = ReportDocument(
      kind: ReportKind.students,
      from: from,
      to: to,
      columns: const ['Student'],
      rows: List.generate(120, (index) => ['Student $index — Jaipur']),
    );
    final pdf = ascii.decode(ReportExporter.pdf(report));
    expect(pdf, startsWith('%PDF-1.4'));
    expect(pdf, contains('/Count 3'));
    expect(pdf, endsWith('%%EOF\n'));
  });
}
