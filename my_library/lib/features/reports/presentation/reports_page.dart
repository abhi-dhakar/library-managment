import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:my_library/core/services/native_actions.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/reports/data/report_datasource.dart';
import 'package:my_library/features/reports/domain/report_document.dart';
import 'package:my_library/features/reports/domain/report_exporter.dart';
import 'package:my_library/features/auth/data/supabase_client.dart';

final reportDatasourceProvider = Provider<ReportDatasource>(
  (ref) => ReportDatasource(ref.watch(supabaseClientProvider)),
);

enum _Period { weekly('Weekly'), monthly('Monthly'), yearly('Yearly'), custom('Custom range');
  const _Period(this.label);
  final String label;
}

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});
  @override ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  ReportKind _kind = ReportKind.students;
  _Period _period = _Period.monthly;
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  String? _batchId;
  Future<ReportDocument>? _reportFuture;
  var _isSaving = false;

  void _setPeriod(_Period period) {
    if (period == _Period.custom) {
      _chooseDates();
      return;
    }
    final now = DateTime.now();
    setState(() {
      _period = period;
      _to = DateTime(now.year, now.month, now.day);
      switch (period) {
        case _Period.weekly:
          _from = _to.subtract(Duration(days: _to.weekday - 1));
          break;
        case _Period.monthly:
          _from = DateTime(now.year, now.month);
          break;
        case _Period.yearly:
          _from = DateTime(now.year);
          break;
        case _Period.custom:
          break;
      }
      _reportFuture = null;
    });
  }

  Future<void> _chooseDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (range == null || !mounted) return;
    setState(() {
      _period = _Period.custom;
      _from = range.start;
      _to = range.end;
      _reportFuture = null;
    });
  }

  void _runReport() {
    final libraryId = ref.read(currentLibraryIdProvider);
    if (libraryId.isEmpty) {
      AppSnackBar.showError(context, 'Your approved library could not be loaded.');
      return;
    }
    setState(() {
      _reportFuture = ref.read(reportDatasourceProvider).load(
        libraryId: libraryId,
        kind: _kind,
        from: _from,
        to: _to,
        batchId: _batchId,
      );
    });
  }

  Future<void> _save(ReportDocument report, {required bool pdf}) async {
    setState(() => _isSaving = true);
    try {
      final bytes = pdf ? ReportExporter.pdf(report) : ReportExporter.csv(report);
      final extension = pdf ? 'pdf' : 'csv';
      final safeTitle = report.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
      final saved = await NativeActions.saveReport(
        fileName: '$safeTitle-${DateFormat('yyyyMMdd').format(_from)}-${DateFormat('yyyyMMdd').format(_to)}.$extension',
        mimeType: pdf ? 'application/pdf' : 'text/csv',
        bytes: bytes,
      );
      if (!mounted) return;
      if (saved) {
        AppSnackBar.show(context, '${pdf ? 'PDF' : 'CSV'} saved.');
      }
    } on Object catch (error) {
      if (mounted) AppSnackBar.showError(context, 'Could not save the report: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final batches = ref.watch(batchesProvider).items;
    return Scaffold(
      appBar: AppBar(title: const Text('Reports & exports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<ReportKind>(
            value: _kind,
            decoration: const InputDecoration(labelText: 'Report'),
            items: ReportKind.values.map((kind) => DropdownMenuItem(value: kind, child: Text(kind.label))).toList(),
            onChanged: (value) => setState(() { _kind = value ?? _kind; _reportFuture = null; }),
          ),
          if (_kind != ReportKind.seatOccupancy) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<_Period>(
              value: _period,
              decoration: const InputDecoration(labelText: 'Date range'),
              items: _Period.values.map((period) => DropdownMenuItem(value: period, child: Text(period.label))).toList(),
              onChanged: (value) => _setPeriod(value ?? _period),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _chooseDates,
              icon: const Icon(Icons.date_range_rounded),
              label: Text('${DateFormat.yMMMd().format(_from)} – ${DateFormat.yMMMd().format(_to)}'),
            ),
          ],
          if (_kind == ReportKind.batchStudents || _kind == ReportKind.pendingDues) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: _batchId,
              decoration: const InputDecoration(labelText: 'Batch filter'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('All batches')),
                ...batches.map((batch) => DropdownMenuItem<String?>(value: batch.id, child: Text(batch.name))),
              ],
              onChanged: (value) => setState(() { _batchId = value; _reportFuture = null; }),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _runReport, icon: const Icon(Icons.assessment_outlined), label: const Text('Run report')),
          const SizedBox(height: 16),
          if (_reportFuture == null)
            const EmptyState(title: 'Choose a report', subtitle: 'Select a date range and run the report. Exports use the selected filters.', icon: Icons.insert_chart_outlined)
          else
            FutureBuilder<ReportDocument>(
              future: _reportFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) return const LoadingState(message: 'Preparing report…');
                if (snapshot.hasError) return ErrorState(message: snapshot.error.toString(), onRetry: _runReport);
                final report = snapshot.data!;
                return _ReportPreview(report: report, isSaving: _isSaving, onCsv: () => _save(report, pdf: false), onPdf: () => _save(report, pdf: true));
              },
            ),
        ],
      ),
    );
  }
}

class _ReportPreview extends StatelessWidget {
  const _ReportPreview({required this.report, required this.isSaving, required this.onCsv, required this.onPdf});
  final ReportDocument report;
  final bool isSaving;
  final VoidCallback onCsv, onPdf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(report.title, style: theme.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text('${report.periodLabel}${report.summary.isEmpty ? '' : ' · ${report.summary}'}', style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: isSaving ? null : onCsv, icon: const Icon(Icons.table_view_outlined), label: const Text('Export CSV'))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton.tonalIcon(onPressed: isSaving ? null : onPdf, icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Export PDF'))),
      ]),
      if (report.rows.isEmpty)
        const SizedBox(height: 200, child: Padding(padding: EdgeInsets.only(top: 24), child: EmptyState(title: 'No matching records', subtitle: 'Try a wider date range or remove a filter.')))
      else
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: report.columns.map((column) => DataColumn(label: Text(column))).toList(),
              rows: report.rows.map((row) => DataRow(cells: row.map((cell) => DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: Text(cell, maxLines: 3, overflow: TextOverflow.ellipsis)))).toList())).toList(),
            ),
          ),
        ),
      const SizedBox(height: 20),
      const Text('Reports are loaded from your approved library’s RLS-protected data and are not shared until you export them.'),
    ]);
  }
}
