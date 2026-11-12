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
import 'package:my_library/features/fees/domain/fee_provider.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';

class FeesPage extends ConsumerStatefulWidget {
  const FeesPage({super.key, this.initialStudentId});
  final String? initialStudentId;
  @override ConsumerState<FeesPage> createState() => _FeesPageState();
}

class _FeesPageState extends ConsumerState<FeesPage> {
  int? _month, _year;
  String? _studentId;
  @override void initState() { super.initState(); _studentId = widget.initialStudentId; }
  @override void didUpdateWidget(covariant FeesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStudentId != widget.initialStudentId) {
      _studentId = widget.initialStudentId;
    }
  }

  void _reload() { ref.invalidate(feeLedgerProvider); ref.invalidate(feeOverviewProvider); }
  Future<void> _add(List<StudentModel> students) async {
    if (students.isEmpty) { AppSnackBar.showError(context, 'Add a student before creating a fee.'); return; }
    final value = await showModalBottomSheet<_FeeInput>(context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => _FeeEditor(students: students, selectedStudentId: _studentId));
    if (value == null || !mounted) return;
    try {
      await ref.read(feeDatasourceProvider).create(libraryId: ref.read(currentLibraryIdProvider), studentId: value.studentId!, type: value.type,
        month: value.month, year: value.year, amount: value.amount, date: value.date, notes: value.notes);
      _reload(); AppSnackBar.show(context, 'Fee added.');
    } on Failure catch (e) { AppSnackBar.showError(context, e.userMessage); }
  }
  Future<void> _edit(FeeRecord record) async {
    final value = await showModalBottomSheet<_FeeInput>(context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => _FeeEditor(existing: record));
    if (value == null || !mounted) return;
    try {
      await ref.read(feeDatasourceProvider).update(id: record.id, type: value.type, month: value.month, year: value.year, amount: value.amount, date: value.date, notes: value.notes);
      _reload(); AppSnackBar.show(context, 'Fee details updated.');
    } on Failure catch (e) { AppSnackBar.showError(context, e.userMessage); }
  }
  Future<void> _pay(FeeRecord record) async {
    final value = await showModalBottomSheet<_PaymentInput>(context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => _PaymentEditor(record: record));
    if (value == null || !mounted) return;
    try {
      await ref.read(feeDatasourceProvider).recordPayment(libraryId: ref.read(currentLibraryIdProvider), studentId: record.studentId, feeId: record.id,
        amount: value.amount, method: value.method, date: value.date, notes: value.notes);
      _reload(); AppSnackBar.show(context, 'Payment recorded.');
    } on Failure catch (e) { AppSnackBar.showError(context, e.userMessage); }
  }

  @override Widget build(BuildContext context) {
    final ledger = ref.watch(feeLedgerProvider), overview = ref.watch(feeOverviewProvider);
    final directory = ref.watch(studentDirectoryProvider);
    final allStudents = directory.students;
    return Scaffold(
      appBar: AppBar(title: const Text('Fees & Payments'), actions: [IconButton(onPressed: _reload, icon: const Icon(Icons.refresh), tooltip: 'Refresh')]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(allStudents), icon: const Icon(Icons.add), label: const Text('Add fee')),
      body: RefreshIndicator(onRefresh: () async => _reload(), child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        overview.when(data: (stats) => Wrap(spacing: 10, runSpacing: 10, children: [
          _stat('Today', stats.today, Icons.today), _stat('This month', stats.month, Icons.calendar_month),
          _stat('Pending', stats.pending, Icons.pending_actions, color: Theme.of(context).colorScheme.error),
          _stat('Students due', stats.studentsPending.toDouble(), Icons.people_alt, isCount: true),
          _stat('Cash this month', stats.cash, Icons.payments), _stat('Online this month', stats.online, Icons.account_balance),
        ]), error: (e, _) => Text('Fee summary unavailable: $e'), loading: () => const LinearProgressIndicator()),
        const SizedBox(height: 18),
        Row(children: [Expanded(child: DropdownButtonFormField<String?>(value: _studentId, isExpanded: true, decoration: const InputDecoration(labelText: 'Student'),
          items: [const DropdownMenuItem<String?>(value: null, child: Text('All students')), ...allStudents.map((s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.fullName, overflow: TextOverflow.ellipsis)))],
          onChanged: (v) => setState(() => _studentId = v))), const SizedBox(width: 8),
          Expanded(child: DropdownButtonFormField<int?>(value: _month, decoration: const InputDecoration(labelText: 'Month'),
            items: [const DropdownMenuItem<int?>(value: null, child: Text('All months')), ...List.generate(12, (i) => DropdownMenuItem<int?>(value: i + 1, child: Text(DateFormat.MMMM().format(DateTime(2020, i + 1)))))],
            onChanged: (v) => setState(() => _month = v))) ]),
        const SizedBox(height: 8),
        DropdownButtonFormField<int?>(value: _year, decoration: const InputDecoration(labelText: 'Billing year'),
          items: [const DropdownMenuItem<int?>(value: null, child: Text('All years')), ...List.generate(DateTime.now().year - 2000 + 6, (i) { final y = 2000 + i; return DropdownMenuItem<int?>(value: y, child: Text('$y')); })],
          onChanged: (v) => setState(() => _year = v)),
        const SizedBox(height: 12),
        ledger.when(data: (records) {
          final visible = records.where((r) => (_studentId == null || r.studentId == _studentId) && (_month == null || r.month == _month) && (_year == null || r.year == _year)).toList();
          if (visible.isEmpty) return const Padding(padding: EdgeInsets.only(top: 48), child: EmptyState(title: 'No fee records', subtitle: 'Add a fee to start tracking dues.', icon: Icons.receipt_long));
          return Column(children: visible.map((r) => _FeeCard(record: r, onEdit: () => _edit(r), onPay: () => _pay(r))).toList());
        }, error: (e, _) => ErrorState(message: e.toString(), onRetry: _reload), loading: () => const LoadingState()),
      ])),
    );
  }
  Widget _stat(String label, double amount, IconData icon, {Color? color, bool isCount = false}) => SizedBox(width: (MediaQuery.sizeOf(context).width - 42) / 2,
    child: StatCard(label: label, value: isCount ? amount.toInt().toString() : MoneyFormat.amount(amount), icon: icon, color: color));
}

class _FeeCard extends StatelessWidget {
  const _FeeCard({required this.record, required this.onEdit, required this.onPay});
  final FeeRecord record; final VoidCallback onEdit, onPay;
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final date = DateFormat.yMMMd().format(record.date);
    final statusColor = record.remaining == 0 ? Colors.green : record.paid > 0 ? Colors.orange : theme.colorScheme.error;
    return Card(margin: const EdgeInsets.only(bottom: 10), child: ExpansionTile(
      leading: CircleAvatar(child: Icon(Icons.receipt_long, color: theme.colorScheme.primary)),
      title: Text(record.studentName, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${record.type} · ${DateFormat.MMMM().format(DateTime(2020, record.month))} ${record.year} · $date'),
      trailing: Text(record.status, style: TextStyle(color: statusColor, fontWeight: FontWeight.w600)),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        _line('Total fee', record.amount), _line('Paid', record.paid), _line('Remaining', record.remaining, emphasized: true),
        if (record.notes.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text('Notes: ${record.notes}')),
        const Divider(),
        Align(alignment: Alignment.centerLeft, child: Text('Payment history', style: theme.textTheme.titleSmall)),
        if (record.payments.isEmpty) const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No payments yet.')))
        else ...record.payments.map((p) => ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.check_circle_outline),
          title: Text('${MoneyFormat.amount(p.amount)} · ${p.method}'), subtitle: Text('${DateFormat.yMMMd().format(p.date)}${p.notes.isEmpty ? '' : ' · ${p.notes}'}'))),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined), label: const Text('Edit fee')),
          if (record.remaining > 0) FilledButton.tonalIcon(onPressed: onPay, icon: const Icon(Icons.add_card), label: const Text('Record payment'))]),
      ],
    ));
  }
  Widget _line(String label, double value, {bool emphasized = false}) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [Expanded(child: Text(label, style: emphasized ? const TextStyle(fontWeight: FontWeight.bold) : null)), Text(MoneyFormat.amount(value), style: emphasized ? const TextStyle(fontWeight: FontWeight.bold) : null)]));
}

class _FeeInput { const _FeeInput(this.studentId, this.type, this.month, this.year, this.amount, this.date, this.notes); final String? studentId; final String type; final int month, year; final double amount; final DateTime date; final String notes; }
class _PaymentInput { const _PaymentInput(this.amount, this.method, this.date, this.notes); final double amount; final String method; final DateTime date; final String notes; }

class _FeeEditor extends StatefulWidget {
  const _FeeEditor({this.students = const [], this.selectedStudentId, this.existing});
  final List<StudentModel> students; final String? selectedStudentId; final FeeRecord? existing;
  @override State<_FeeEditor> createState() => _FeeEditorState();
}
class _FeeEditorState extends State<_FeeEditor> {
  final _form = GlobalKey<FormState>(); late final TextEditingController _amount, _notes;
  String? _student; String _type = 'Monthly'; late int _month, _year; late DateTime _date;
  @override void initState() { super.initState(); final r=widget.existing; _amount=TextEditingController(text: r?.amount.toStringAsFixed(2)); _notes=TextEditingController(text:r?.notes ?? ''); _student=widget.selectedStudentId ?? (widget.students.isEmpty?null:widget.students.first.id); _type=r?.type ?? 'Monthly'; _month=r?.month ?? DateTime.now().month; _year=r?.year ?? DateTime.now().year; _date=r?.date ?? DateTime.now(); }
  @override void dispose(){_amount.dispose();_notes.dispose();super.dispose();}
  @override Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(left:20,right:20,top:20,bottom:MediaQuery.viewInsetsOf(context).bottom+20), child: SingleChildScrollView(child: Form(key:_form, child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
    Text(widget.existing == null ? 'Add fee' : 'Edit fee', style: Theme.of(context).textTheme.titleLarge), const SizedBox(height:16),
    if(widget.existing==null) ...[DropdownButtonFormField<String>(value:_student, decoration:const InputDecoration(labelText:'Student'), items:widget.students.map((s)=>DropdownMenuItem(value:s.id,child:Text('${s.fullName} · ${s.mobile}',overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setState(()=>_student=v)),const SizedBox(height:12)],
    DropdownButtonFormField<String>(value:_type,decoration:const InputDecoration(labelText:'Fee type'),items:['Monthly','Admission','Other'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>_type=v ?? 'Monthly')),
    const SizedBox(height:12), Row(children:[Expanded(child:DropdownButtonFormField<int>(value:_month,decoration:const InputDecoration(labelText:'Billing month'),items:List.generate(12,(i)=>DropdownMenuItem(value:i+1,child:Text(DateFormat.MMMM().format(DateTime(2020,i+1))))),onChanged:(v)=>setState(()=>_month=v ?? _month))),const SizedBox(width:10),Expanded(child:TextFormField(initialValue:'$_year',decoration:const InputDecoration(labelText:'Billing year'),keyboardType:TextInputType.number,validator:(v)=>int.tryParse(v ?? '')==null?'Enter year':null,onChanged:(v){final n=int.tryParse(v);if(n!=null)_year=n;}))]),
    const SizedBox(height:12),TextFormField(controller:_amount,decoration:const InputDecoration(labelText:'Fee amount (₹)'),keyboardType:const TextInputType.numberWithOptions(decimal:true),validator:(v){final n=double.tryParse(v ?? '');return n==null||n<=0?'Enter an amount greater than zero':null;}),
    const SizedBox(height:12),OutlinedButton.icon(onPressed:() async {final d=await showDatePicker(context:context,initialDate:_date,firstDate:DateTime(2000),lastDate:DateTime(2200));if(d!=null)setState(()=>_date=d);},icon:const Icon(Icons.event),label:Text('Fee date: ${DateFormat.yMMMd().format(_date)}')),
    const SizedBox(height:12),TextFormField(controller:_notes,decoration:const InputDecoration(labelText:'Notes (optional)'),maxLines:2),const SizedBox(height:18),
    AppButton(child:Text(widget.existing==null?'Save fee':'Update fee'),onPressed:(){if(!_form.currentState!.validate())return;final amount=double.parse(_amount.text);Navigator.pop(context,_FeeInput(_student,_type,_month,_year,amount,_date,_notes.text.trim()));}),
  ]))));
}

class _PaymentEditor extends StatefulWidget { const _PaymentEditor({required this.record}); final FeeRecord record; @override State<_PaymentEditor> createState()=>_PaymentEditorState(); }
class _PaymentEditorState extends State<_PaymentEditor>{final _form=GlobalKey<FormState>();final _amount=TextEditingController();final _notes=TextEditingController();String _method='Cash';DateTime _date=DateTime.now();@override void dispose(){_amount.dispose();_notes.dispose();super.dispose();}
@override Widget build(BuildContext context)=>Padding(padding:EdgeInsets.only(left:20,right:20,top:20,bottom:MediaQuery.viewInsetsOf(context).bottom+20),child:SingleChildScrollView(child:Form(key:_form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[Text('Record payment',style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:8),Text('${widget.record.studentName} · ${DateFormat.MMMM().format(DateTime(2020,widget.record.month))} ${widget.record.year} · Remaining ${MoneyFormat.amount(widget.record.remaining)}'),const SizedBox(height:14),TextFormField(controller:_amount,decoration:const InputDecoration(labelText:'Payment amount (₹)'),keyboardType:const TextInputType.numberWithOptions(decimal:true),validator:(v){final n=double.tryParse(v??'');return n==null||n<=0?'Enter a positive amount':n>widget.record.remaining?'Cannot exceed remaining balance':null;}),const SizedBox(height:12),DropdownButtonFormField<String>(value:_method,decoration:const InputDecoration(labelText:'Payment method'),items:['Cash','UPI','Bank'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>_method=v??'Cash')),const SizedBox(height:12),OutlinedButton.icon(onPressed:()async{final d=await showDatePicker(context:context,initialDate:_date,firstDate:DateTime(2000),lastDate:DateTime(2200));if(d!=null)setState(()=>_date=d);},icon:const Icon(Icons.event),label:Text('Payment date: ${DateFormat.yMMMd().format(_date)}')),const SizedBox(height:12),TextFormField(controller:_notes,decoration:const InputDecoration(labelText:'Notes (optional)'),maxLines:2),const SizedBox(height:18),AppButton(child:const Text('Save payment'),onPressed:(){if(!_form.currentState!.validate())return;Navigator.pop(context,_PaymentInput(double.parse(_amount.text),_method,_date,_notes.text.trim()));})]))));}
