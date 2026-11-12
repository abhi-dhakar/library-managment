import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_dialogs.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_filters.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';
import 'package:my_library/features/students/presentation/student_form_sheet.dart';
import 'package:my_library/features/students/presentation/student_transfer_sheet.dart';

/// The profile of one student (Phase 2.5): contact details, batch, fee and
/// billing cycle, the seats they hold, the seat history, and the two status
/// actions.
///
/// A departure is a **deactivation**, never a delete: the record, its seats
/// history and (Phase 3) its fee ledger survive, so a student who comes back
/// later is still the same account.
class StudentDetailsSheet extends ConsumerStatefulWidget {
  const StudentDetailsSheet({super.key, required this.studentId});

  final String studentId;

  static Future<void> show(BuildContext context, String studentId) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StudentDetailsSheet(studentId: studentId),
    );
  }

  @override
  ConsumerState<StudentDetailsSheet> createState() =>
      _StudentDetailsSheetState();
}

class _StudentDetailsSheetState extends ConsumerState<StudentDetailsSheet> {
  Future<void> _edit(StudentModel student) async {
    await StudentFormSheet.show(context, student: student);
  }

  Future<void> _transfer(StudentModel student, StudentAllocation allocation) {
    return StudentTransferSheet.show(
      context,
      student: student,
      allocation: allocation,
    );
  }

  Future<void> _deactivate(StudentModel student) async {
    final reason = await AppDialogs.prompt(
      context,
      title: 'Deactivate ${student.fullName}?',
      message:
          'The student keeps their record and their seat history — this is '
          'never a delete. Their free seats are released.',
      label: 'Reason (optional)',
      hint: 'Left for exams, moved city…',
      confirmLabel: 'Deactivate',
      isDestructive: true,
    );
    if (reason == null || !mounted) return;

    final released = await ref
        .read(studentDirectoryProvider.notifier)
        .deactivateStudent(studentId: student.id, reason: reason);
    if (!mounted) return;

    if (released != null) {
      AppSnackBar.show(
        context,
        released == 0
            ? '${student.fullName} deactivated.'
            : '${student.fullName} deactivated and '
                  '$released seat(s) released.',
      );
      return;
    }

    final error = ref.read(studentDirectoryProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not deactivate the student.',
    );
  }

  Future<void> _activate(StudentModel student) async {
    final done = await ref
        .read(studentDirectoryProvider.notifier)
        .activateStudent(student.id);
    if (!mounted) return;

    if (done) {
      AppSnackBar.show(
        context,
        '${student.fullName} is active again. Allocate a seat to continue.',
      );
      return;
    }

    final error = ref.read(studentDirectoryProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not activate the student.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final directoryState = ref.watch(studentDirectoryProvider);
    final student = directoryState.studentById(widget.studentId);

    if (student == null) {
      return AppBottomSheet(
        title: 'Student',
        children: [
          if (directoryState.isLoading && !directoryState.hasLoaded)
            const LoadingState(message: 'Loading student…')
          else
            EmptyState(
              icon: Icons.person_off_rounded,
              title: 'This student is no longer listed',
              subtitle: 'Pull to refresh and try again.',
              action: FilledButton(
                onPressed: () {
                  ref.read(studentDirectoryProvider.notifier).load();
                  Navigator.of(context).pop();
                },
                child: const Text('Refresh'),
              ),
            ),
        ],
      );
    }

    final activeSeats = activeAllocationsFor(
      directoryState.allocationsByStudent,
      student.id,
    );
    final history = allocationHistoryFor(
      directoryState.allocationsByStudent,
      student.id,
    );
    final batches = ref.watch(batchesProvider).items;
    final batchName = _batchName(batches, student.batchId);
    final isSaving = directoryState.isSaving;

    return AppBottomSheet(
      title: student.fullName,
      subtitle:
          '${student.statusLabel}  •  ${seatSummary(directoryState.allocationsByStudent, student.id)}',
      children: [
        if (!student.isActive) _DeactivationNotice(student: student),
        if (!student.isActive) const SizedBox(height: 16),
        _Section(
          title: 'Contact',
          children: [
            _DetailRow(
              icon: Icons.phone_rounded,
              label: 'Mobile',
              value: student.mobile,
            ),
            _DetailRow(
              icon: Icons.family_restroom_rounded,
              label: 'Guardian',
              value: student.guardianMobile.trim().isEmpty
                  ? 'Not recorded'
                  : student.guardianMobile,
            ),
            _DetailRow(
              icon: Icons.home_rounded,
              label: 'Address',
              value: student.address.trim().isEmpty
                  ? 'Not recorded'
                  : student.address,
            ),
            _DetailRow(
              icon: Icons.event_rounded,
              label: 'Joined',
              value: student.joinedOn == null
                  ? 'Not recorded'
                  : DateFormat(
                      'dd MMM yyyy',
                    ).format(student.joinedOn!.toLocal()),
            ),
          ],
        ),
        _Section(
          title: 'Batch and fees',
          children: [
            _DetailRow(
              icon: Icons.schedule_rounded,
              label: 'Batch',
              value: batchName ?? 'Not assigned',
            ),
            _DetailRow(
              icon: Icons.currency_rupee_rounded,
              label: 'Monthly fee',
              value: student.feeLabel,
            ),
            _DetailRow(
              icon: Icons.event_repeat_rounded,
              label: 'Billing',
              value: student.dueDayLabel,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.of(context).pop();
                  router.go('/fees', extra: student.id);
                },
                icon: const Icon(Icons.receipt_long_rounded),
                label: const Text('View fee history and dues'),
              ),
            ),
          ],
        ),
        if (student.notes.trim().isNotEmpty)
          _Section(
            title: 'Notes',
            children: [
              Text(student.notes, style: theme.textTheme.bodyMedium),
            ],
          ),
        _Section(
          title: 'Seats',
          children: [
            if (activeSeats.isEmpty)
              Text(
                student.isActive
                    ? 'No seat allocated. Allocate one from the seat matrix.'
                    : 'Inactive students hold no seat.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final allocation in activeSeats)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.chair_alt_rounded),
                  title: Text(allocation.seatLabel),
                  subtitle: Text(
                    '${allocation.batchName}  •  since '
                    '${_shortDate(allocation.startedOn)}',
                  ),
                  trailing: student.isActive
                      ? TextButton(
                          onPressed: () => _transfer(student, allocation),
                          child: const Text('Transfer'),
                        )
                      : null,
                ),
          ],
        ),
        if (history.isNotEmpty)
          _Section(
            title: 'Seat history',
            children: [
              for (final row in history)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.history_rounded),
                  title: Text('${row.seatLabel} • ${row.batchName}'),
                  subtitle: Text(
                    'Released ${_shortDate(row.releasedAt)}'
                    '${row.releaseReason.isEmpty ? '' : ' • ${row.releaseReason}'}',
                  ),
                ),
            ],
          ),
        const SizedBox(height: 8),
        AppButton(
          isLoading: isSaving,
          onPressed: () => _edit(student),
          child: const Text('Edit student'),
        ),
        const SizedBox(height: 8),
        if (student.isActive)
          OutlinedButton.icon(
            onPressed: isSaving ? null : () => _deactivate(student),
            icon: const Icon(Icons.person_off_rounded),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            label: const Text('Deactivate student'),
          )
        else
          OutlinedButton.icon(
            onPressed: isSaving ? null : () => _activate(student),
            icon: const Icon(Icons.person_rounded),
            label: const Text('Activate student'),
          ),
        const SizedBox(height: 8),
        Text(
          'Students are deactivated, never deleted, so their seat and fee '
          'history is preserved.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  String? _batchName(List<BatchModel> batches, String? batchId) {
    if (batchId == null) return null;
    for (final batch in batches) {
      if (batch.id == batchId) return batch.name;
    }
    return null;
  }

  String _shortDate(DateTime? value) {
    if (value == null) return '—';
    return DateFormat('dd MMM yyyy').format(value.toLocal());
  }
}

/// Shown at the top of a deactivated profile, with the reason and date.
class _DeactivationNotice extends StatelessWidget {
  const _DeactivationNotice({required this.student});

  final StudentModel student;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reason = student.deactivationReason.trim();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.person_off_rounded,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              reason.isEmpty
                  ? student.departureLabel
                  : '${student.departureLabel} — $reason',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Labelled block of the profile sheet.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

/// One label/value line of the profile.
class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
