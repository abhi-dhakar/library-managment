import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_library/core/services/native_actions.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/fees/domain/fee_provider.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';
import 'package:my_library/features/messaging/domain/message_composer.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';

enum _TargetMode {
  individual('One student'),
  selected('Multiple selected students'),
  allActive('All active students'),
  pending('Students with pending fees'),
  batch('Students in a selected batch');

  const _TargetMode(this.label);
  final String label;
}

class MessagingPage extends ConsumerStatefulWidget {
  const MessagingPage({super.key});

  @override
  ConsumerState<MessagingPage> createState() => _MessagingPageState();
}

class _MessagingPageState extends ConsumerState<MessagingPage> {
  _TargetMode _target = _TargetMode.individual;
  MessageTemplate _template = MessageTemplate.feeReminder;
  final Set<String> _selectedStudents = {};
  final _body = TextEditingController();
  String? _individualId;
  String? _batchId;
  String _countryCode = '91';
  List<_QueuedMessage>? _queue;
  var _nextIndex = 0;
  var _isOpening = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  void _resetQueue() {
    _queue = null;
    _nextIndex = 0;
  }

  List<StudentModel> _recipients(
    List<StudentModel> students,
    List<FeeRecord> fees,
  ) {
    switch (_target) {
      case _TargetMode.individual:
        return students.where((s) => s.id == _individualId).toList();
      case _TargetMode.selected:
        return students.where((s) => _selectedStudents.contains(s.id)).toList();
      case _TargetMode.allActive:
        return students.where((s) => s.isActive).toList();
      case _TargetMode.pending:
        final dueIds = fees.where((fee) => fee.remaining > 0).map((fee) => fee.studentId).toSet();
        return students.where((s) => s.isActive && dueIds.contains(s.id)).toList();
      case _TargetMode.batch:
        return students.where((s) => s.isActive && s.batchId == _batchId).toList();
    }
  }

  Future<void> _openNext({
    required List<StudentModel> students,
    required List<FeeRecord> fees,
    required String libraryName,
  }) async {
    if (_isOpening) return;
    if (_queue == null || _nextIndex >= _queue!.length) {
      final recipients = _recipients(students, fees);
      final queue = <_QueuedMessage>[];
      var skipped = 0;
      for (final student in recipients) {
        final message = MessageComposer.compose(
          template: _template,
          student: student,
          libraryName: libraryName,
          feeRecords: fees,
          body: _body.text,
        );
        final phone = MessageComposer.normalizePhone(
          student.mobile,
          countryCode: _countryCode,
        );
        if (message == null || phone.length < 10) {
          skipped++;
          continue;
        }
        queue.add(_QueuedMessage(student: student, phone: phone, message: message));
      }
      if (queue.isEmpty) {
        AppSnackBar.showError(
          context,
          recipients.isEmpty
              ? 'Choose at least one eligible student.'
              : 'No selected student has a usable mobile number and message.',
        );
        return;
      }
      setState(() {
        _queue = queue;
        _nextIndex = 0;
      });
      if (skipped > 0 && mounted) {
        AppSnackBar.show(context, '$skipped recipient(s) skipped (no mobile or matching fee/payment).');
      }
    }

    final item = _queue![_nextIndex];
    setState(() => _isOpening = true);
    try {
      await NativeActions.openWhatsApp(phone: item.phone, message: item.message);
      if (!mounted) return;
      setState(() => _nextIndex++);
      AppSnackBar.show(context, 'WhatsApp opened for ${item.student.fullName}. Review and send it there.');
    } on Object catch (error) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'Could not open WhatsApp: $error');
    } finally {
      if (mounted) setState(() => _isOpening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentsState = ref.watch(studentDirectoryProvider);
    final batchesState = ref.watch(batchesProvider);
    final feesState = ref.watch(feeLedgerProvider);
    final member = ref.watch(currentMemberProvider);
    final students = studentsState.students;
    final fees = feesState.asData?.value ?? const <FeeRecord>[];
    final libraryName = member?.libraryName.trim().isNotEmpty == true
        ? member!.libraryName
        : 'Your library';
    final candidates = _recipients(students, fees);
    final currentQueue = _queue;
    final nextMessage = currentQueue != null && _nextIndex < currentQueue.length
        ? currentQueue[_nextIndex]
        : null;

    if (studentsState.isLoading && !studentsState.hasLoaded) {
      return const Scaffold(body: LoadingState(message: 'Loading students…'));
    }
    if (studentsState.error != null && students.isEmpty) {
      return Scaffold(body: ErrorState(
        message: studentsState.error!.userMessage,
        onRetry: () => ref.read(studentDirectoryProvider.notifier).load(),
      ));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('WhatsApp messages')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const OwnerReviewNotice(),
          const SizedBox(height: 16),
          DropdownButtonFormField<_TargetMode>(
            value: _target,
            decoration: const InputDecoration(labelText: 'Recipients'),
            items: _TargetMode.values.map((mode) => DropdownMenuItem(value: mode, child: Text(mode.label))).toList(),
            onChanged: (value) => setState(() { _target = value ?? _target; _resetQueue(); }),
          ),
          if (_target == _TargetMode.individual) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _individualId,
              decoration: const InputDecoration(labelText: 'Student'),
              items: students.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.fullName} · ${s.mobile}', overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (value) => setState(() { _individualId = value; _resetQueue(); }),
            ),
          ],
          if (_target == _TargetMode.selected) ...[
            const SizedBox(height: 8),
            Text('Select students', style: Theme.of(context).textTheme.titleSmall),
            ...students.map((student) => CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _selectedStudents.contains(student.id),
              title: Text(student.fullName),
              subtitle: Text('${student.mobile} · ${student.statusLabel}'),
              onChanged: (selected) => setState(() {
                if (selected == true) { _selectedStudents.add(student.id); } else { _selectedStudents.remove(student.id); }
                _resetQueue();
              }),
            )),
          ],
          if (_target == _TargetMode.batch) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _batchId,
              decoration: const InputDecoration(labelText: 'Batch'),
              items: batchesState.items.map((batch) => DropdownMenuItem(value: batch.id, child: Text(batch.name))).toList(),
              onChanged: (value) => setState(() { _batchId = value; _resetQueue(); }),
            ),
          ],
          if (_target == _TargetMode.pending && feesState.hasError)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('Pending fee list is unavailable: ${feesState.error}')),
          const SizedBox(height: 12),
          DropdownButtonFormField<MessageTemplate>(
            value: _template,
            decoration: const InputDecoration(labelText: 'Message template'),
            items: MessageTemplate.values.map((template) => DropdownMenuItem(value: template, child: Text(template.label))).toList(),
            onChanged: (value) => setState(() { _template = value ?? _template; _resetQueue(); }),
          ),
          if (_template == MessageTemplate.announcement || _template == MessageTemplate.custom) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _body,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Message',
                hintText: 'Use {name} and {library} for personalization',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(_resetQueue),
            ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            SizedBox(width: 112, child: TextFormField(
              initialValue: _countryCode,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Country code', prefixText: '+'),
              onChanged: (value) => setState(() { _countryCode = value; _resetQueue(); }),
            )),
            const SizedBox(width: 12),
            Expanded(child: Text('${candidates.length} recipient(s) match this selection', style: Theme.of(context).textTheme.bodySmall)),
          ]),
          if (_template == MessageTemplate.feeReminder && feesState.isLoading)
            const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_template == MessageTemplate.paymentConfirmation && feesState.isLoading)
            const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          const SizedBox(height: 16),
          if (nextMessage != null) ...[
            Text('Next draft for ${nextMessage.student.fullName}', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            SelectableText(nextMessage.message),
            const SizedBox(height: 12),
          ] else if (_queue != null && _nextIndex >= _queue!.length)
            const Text('All selected drafts were opened. Each must be reviewed and sent in WhatsApp.'),
          FilledButton.icon(
            onPressed: _isOpening || (feesState.isLoading && (_template == MessageTemplate.feeReminder || _template == MessageTemplate.paymentConfirmation))
                ? null
                : () => _openNext(students: students, fees: fees, libraryName: libraryName),
            icon: _isOpening ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.open_in_new_rounded),
            label: Text(_buttonLabel(candidates.length)),
          ),
        ],
      ),
    );
  }

  String _buttonLabel(int eligibleCount) {
    if (_isOpening) return 'Opening WhatsApp…';
    if (_queue != null && _nextIndex < _queue!.length) {
      return _nextIndex == 0 ? 'Open WhatsApp draft (1/${_queue!.length})' : 'Open next draft (${_nextIndex + 1}/${_queue!.length})';
    }
    if (_queue != null && _queue!.isNotEmpty) return 'Start this handoff again';
    return eligibleCount > 1 ? 'Prepare and open first draft' : 'Prepare and open WhatsApp';
  }
}

class OwnerReviewNotice extends StatelessWidget {
  const OwnerReviewNotice({super.key});

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: const Padding(
      padding: EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded),
        SizedBox(width: 10),
        Expanded(child: Text(
          'This opens WhatsApp with a draft only. Review and send each message yourself. '
          'For multiple students, tap once per recipient; nothing is sent automatically.',
        )),
      ]),
    ),
  );
}

class _QueuedMessage {
  const _QueuedMessage({required this.student, required this.phone, required this.message});
  final StudentModel student;
  final String phone;
  final String message;
}
