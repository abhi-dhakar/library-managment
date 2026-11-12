import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/utils/money_format.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/core/widgets/stat_card.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/fees/data/fee_datasource.dart';
import 'package:my_library/features/fees/domain/fee_provider.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';

class FeesPage extends ConsumerStatefulWidget {
  const FeesPage({super.key, this.initialStudentId});
  final String? initialStudentId;

  @override
  ConsumerState<FeesPage> createState() => _FeesPageState();
}

class _FeesPageState extends ConsumerState<FeesPage> {
  int? _month, _year;
  String? _studentId;
  bool _isSavingPayment = false;
  _FailedPayment? _failedPayment;

  @override
  void initState() {
    super.initState();
    _studentId = widget.initialStudentId;
  }

  @override
  void didUpdateWidget(covariant FeesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStudentId != widget.initialStudentId) {
      _studentId = widget.initialStudentId;
    }
  }

  void _reload() {
    ref.invalidate(feeLedgerProvider);
    ref.invalidate(feeOverviewProvider);
  }

  Future<void> _pay(FeeRecord record) async {
    if (_isSavingPayment) return;
    final input = await showModalBottomSheet<_PaymentInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PaymentEditor(record: record),
    );
    if (input == null || !mounted) return;
    await _submitPayment(record, input);
  }

  Future<void> _retryPayment() async {
    final failed = _failedPayment;
    if (failed == null) return;
    await _submitPayment(failed.record, failed.input);
  }

  Future<void> _submitPayment(FeeRecord record, _PaymentInput input) async {
    if (_isSavingPayment) return;
    setState(() => _isSavingPayment = true);
    try {
      await ref.read(feeDatasourceProvider).recordPayment(
        libraryId: ref.read(currentLibraryIdProvider),
        studentId: record.studentId,
        feeId: record.id,
        amount: input.amount,
        method: input.method,
        date: input.date,
        notes: input.notes,
        idempotencyKey: input.idempotencyKey,
      );
      if (!mounted) return;
      setState(() => _failedPayment = null);
      _reload();
      AppSnackBar.show(context, 'Payment recorded.');
    } on Failure catch (error) {
      if (!mounted) return;
      setState(() => _failedPayment = _FailedPayment(record, input));
      AppSnackBar.showError(context, error.userMessage);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _failedPayment = _FailedPayment(record, input));
      AppSnackBar.showError(context, error.toString());
    } finally {
      if (mounted) setState(() => _isSavingPayment = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(feeLedgerProvider);
    final overview = ref.watch(feeOverviewProvider);
    final records = ledger.asData?.value ?? const <FeeRecord>[];
    final studentNames = <String, String>{
      for (final record in records) record.studentId: record.studentName,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fees & Payments'),
        actions: [
          IconButton(
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            if (_failedPayment != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.sync_problem_outlined),
                  title: const Text('Payment was not confirmed'),
                  subtitle: const Text('Retry uses the same request key, so it cannot record the payment twice.'),
                  trailing: TextButton(
                    onPressed: _isSavingPayment ? null : _retryPayment,
                    child: Text(_isSavingPayment ? 'Saving…' : 'Retry'),
                  ),
                ),
              ),
            overview.when(
              data: (stats) => Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _stat('Today', stats.today, Icons.today),
                  _stat('This month', stats.month, Icons.calendar_month),
                  _stat('Pending', stats.pending, Icons.pending_actions,
                      color: Theme.of(context).colorScheme.error),
                  _stat('Students due', stats.studentsPending.toDouble(),
                      Icons.people_alt, isCount: true),
                  _stat('Cash this month', stats.cash, Icons.payments),
                  _stat('Online this month', stats.online, Icons.account_balance),
                ],
              ),
              error: (error, _) => Text('Fee summary unavailable: $error'),
              loading: () => const LinearProgressIndicator(),
            ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  value: _studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Student'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('All students')),
                    if (_studentId != null && !studentNames.containsKey(_studentId))
                      DropdownMenuItem<String?>(value: _studentId, child: const Text('Selected student')),
                    ...studentNames.entries.map((student) => DropdownMenuItem<String?>(
                      value: student.key,
                      child: Text(student.value, overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (value) => setState(() => _studentId = value),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  value: _month,
                  decoration: const InputDecoration(labelText: 'Month'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('All months')),
                    ...List.generate(12, (index) => DropdownMenuItem<int?>(
                      value: index + 1,
                      child: Text(DateFormat.MMMM().format(DateTime(2020, index + 1))),
                    )),
                  ],
                  onChanged: (value) => setState(() => _month = value),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              value: _year,
              decoration: const InputDecoration(labelText: 'Billing year'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('All years')),
                ...List.generate(DateTime.now().year - 2000 + 6, (index) {
                  final year = 2000 + index;
                  return DropdownMenuItem<int?>(value: year, child: Text('$year'));
                }),
              ],
              onChanged: (value) => setState(() => _year = value),
            ),
            const SizedBox(height: 12),
            ledger.when(
              data: (allRecords) {
                final visible = allRecords.where((record) =>
                    (_studentId == null || record.studentId == _studentId) &&
                    (_month == null || record.month == _month) &&
                    (_year == null || record.year == _year)).toList();
                if (visible.isEmpty) {
                  return const SizedBox(
                    height: 240,
                    child: EmptyState(
                      title: 'No fee records',
                      subtitle: 'Monthly dues are generated from each student’s saved fee and due day.',
                      icon: Icons.receipt_long,
                    ),
                  );
                }
                return Column(
                  children: visible.map((record) => _FeeCard(
                    record: record,
                    isSaving: _isSavingPayment,
                    onPay: () => _pay(record),
                  )).toList(),
                );
              },
              error: (error, _) => ErrorState(message: error.toString(), onRetry: _reload),
              loading: () => const LoadingState(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, double amount, IconData icon,
      {Color? color, bool isCount = false}) => SizedBox(
    width: (MediaQuery.sizeOf(context).width - 42) / 2,
    child: StatCard(
      label: label,
      value: isCount ? amount.toInt().toString() : MoneyFormat.amount(amount),
      icon: icon,
      color: color,
    ),
  );
}

class _FeeCard extends StatelessWidget {
  const _FeeCard({required this.record, required this.isSaving, required this.onPay});
  final FeeRecord record;
  final bool isSaving;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = record.remaining == 0
        ? Colors.green
        : record.paid > 0 ? Colors.orange : theme.colorScheme.error;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: CircleAvatar(child: Icon(Icons.receipt_long, color: theme.colorScheme.primary)),
        title: Text(record.studentName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${record.type} · ${DateFormat.MMMM().format(DateTime(2020, record.month))} ${record.year} · ${DateFormat.yMMMd().format(record.date)}'),
        trailing: Text(record.status, style: TextStyle(color: statusColor, fontWeight: FontWeight.w600)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          _line('Total fee', record.amount),
          _line('Paid', record.paid),
          _line('Remaining', record.remaining, emphasized: true),
          if (record.notes.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text('Notes: ${record.notes}')),
          const Divider(),
          Align(alignment: Alignment.centerLeft, child: Text('Payment history', style: theme.textTheme.titleSmall)),
          if (record.payments.isEmpty)
            const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No payments yet.')))
          else
            ...record.payments.map((payment) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle_outline),
              title: Text('${MoneyFormat.amount(payment.amount)} · ${payment.method}'),
              subtitle: Text('${DateFormat.yMMMd().format(payment.date)}${payment.notes.isEmpty ? '' : ' · ${payment.notes}'}'),
            )),
          if (record.remaining > 0)
            Align(alignment: Alignment.centerRight, child: FilledButton.tonalIcon(
              onPressed: isSaving ? null : onPay,
              icon: const Icon(Icons.add_card),
              label: const Text('Record payment'),
            )),
        ],
      ),
    );
  }

  Widget _line(String label, double value, {bool emphasized = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label, style: emphasized ? const TextStyle(fontWeight: FontWeight.bold) : null)),
      Text(MoneyFormat.amount(value), style: emphasized ? const TextStyle(fontWeight: FontWeight.bold) : null),
    ]),
  );
}

class _PaymentInput {
  const _PaymentInput(this.amount, this.method, this.date, this.notes, this.idempotencyKey);
  final double amount;
  final String method;
  final DateTime date;
  final String notes;
  final String idempotencyKey;
}

class _FailedPayment {
  const _FailedPayment(this.record, this.input);
  final FeeRecord record;
  final _PaymentInput input;
}

class _PaymentEditor extends StatefulWidget {
  const _PaymentEditor({required this.record});
  final FeeRecord record;
  @override
  State<_PaymentEditor> createState() => _PaymentEditorState();
}

class _PaymentEditorState extends State<_PaymentEditor> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  final _idempotencyKey = FeeDatasource.newPaymentRequestKey();
  String _method = 'Cash';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.viewInsetsOf(context).bottom + 20),
    child: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Record payment', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('${widget.record.studentName} · ${DateFormat.MMMM().format(DateTime(2020, widget.record.month))} ${widget.record.year} · Remaining ${MoneyFormat.amount(widget.record.remaining)}'),
            const SizedBox(height: 14),
            TextFormField(
              controller: _amount,
              decoration: const InputDecoration(labelText: 'Payment amount (₹)'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (value) {
                final amount = double.tryParse(value ?? '');
                if (amount == null || amount <= 0) return 'Enter a positive amount';
                if (amount > widget.record.remaining) return 'Cannot exceed remaining balance';
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _method,
              decoration: const InputDecoration(labelText: 'Payment method'),
              items: ['Cash', 'UPI', 'Bank'].map((method) => DropdownMenuItem(value: method, child: Text(method))).toList(),
              onChanged: (value) => setState(() => _method = value ?? 'Cash'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final selected = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2200));
                if (selected != null) setState(() => _date = selected);
              },
              icon: const Icon(Icons.event),
              label: Text('Payment date: ${DateFormat.yMMMd().format(_date)}'),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _notes, decoration: const InputDecoration(labelText: 'Notes (optional)'), maxLines: 2),
            const SizedBox(height: 18),
            AppButton(
              child: const Text('Save payment'),
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                Navigator.pop(context, _PaymentInput(
                  double.parse(_amount.text), _method, _date, _notes.text.trim(), _idempotencyKey,
                ));
              },
            ),
          ],
        ),
      ),
    ),
  );
}
