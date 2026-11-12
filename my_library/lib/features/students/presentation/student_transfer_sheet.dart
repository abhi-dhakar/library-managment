import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';
import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';

/// Move a student to another batch — and therefore to a seat of that batch
/// (Phase 2.5 "transfer to another seat or batch").
///
/// The backend releases the old allocation and creates the new one in a single
/// transaction, so the student is never shown without a seat and the history
/// keeps both rows. Moving inside the same batch is allowed as long as the
/// target seat is different.
class StudentTransferSheet extends ConsumerStatefulWidget {
  const StudentTransferSheet({
    super.key,
    required this.student,
    required this.allocation,
  });

  final StudentModel student;
  final StudentAllocation allocation;

  static Future<bool> show(
    BuildContext context, {
    required StudentModel student,
    required StudentAllocation allocation,
  }) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StudentTransferSheet(
        student: student,
        allocation: allocation,
      ),
    );
    return done ?? false;
  }

  @override
  ConsumerState<StudentTransferSheet> createState() =>
      _StudentTransferSheetState();
}

class _StudentTransferSheetState extends ConsumerState<StudentTransferSheet> {
  late String _batchId = widget.allocation.batchId;
  SeatModel? _seat;

  List<SeatModel> _candidates(List<SeatModel> seats) {
    return seats
        .where(
          (seat) =>
              seat.isActive &&
              seat.allowsBatch(_batchId) &&
              seat.allocationFor(_batchId) == null,
        )
        .toList();
  }

  Future<void> _submit() async {
    final seat = _seat;
    if (seat == null) {
      AppSnackBar.showError(context, 'Choose the seat to transfer to.');
      return;
    }

    final done = await ref
        .read(studentDirectoryProvider.notifier)
        .transferBatch(
          allocation: widget.allocation,
          newBatchId: _batchId,
          newSeatId: seat.id,
        );
    if (!mounted) return;

    if (done) {
      AppSnackBar.show(
        context,
        '${widget.student.fullName} moved to seat ${seat.label}.',
      );
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(studentDirectoryProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not transfer the student.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      studentDirectoryProvider.select((state) => state.isSaving),
    );
    final batches = ref.watch(activeBatchesProvider);
    final seats = ref.watch(seatMatrixProvider).seats;
    final candidates = _candidates(seats);

    String selectedBatchName = '';
    for (final batch in batches) {
      if (batch.id == _batchId) selectedBatchName = batch.name;
    }

    return AppBottomSheet(
      title: 'Transfer ${widget.student.fullName}',
      subtitle:
          'Currently: ${widget.allocation.label}. Choose the batch to move '
          'to, then a free seat in it. The old allocation is kept in the '
          'history.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final batch in batches)
              ChoiceChip(
                selected: batch.id == _batchId,
                label: Text(batch.name),
                onSelected: (selected) {
                  if (!selected) return;
                  setState(() {
                    _batchId = batch.id;
                    _seat = null;
                  });
                },
              ),
          ],
        ),
        if (batches.isEmpty)
          Text(
            'Create a batch before transferring a student.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 16),
        if (candidates.isEmpty)
          const EmptyState(
            icon: Icons.event_busy_rounded,
            title: 'No free seat in this batch',
            subtitle:
                'Every seat of this batch is taken or disabled. Free a seat '
                'first, or pick another batch.',
          )
        else
          SizedBox(
            height: 240,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: candidates.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final seat = candidates[index];
                final isSelected = _seat?.id == seat.id;
                final isCurrent =
                    seat.id == widget.allocation.seatId &&
                    _batchId == widget.allocation.batchId;
                return ListTile(
                  selected: isSelected,
                  onTap: isCurrent
                      ? null
                      : () => setState(() => _seat = seat),
                  leading: Icon(
                    isSelected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline,
                  ),
                  title: Text(seat.label, style: theme.textTheme.titleMedium),
                  subtitle: Text(
                    isCurrent
                        ? 'Current seat in this batch'
                        : (seat.batchName ?? 'Any batch'),
                  ),
                  contentPadding: EdgeInsets.zero,
                );
              },
            ),
          ),
        const SizedBox(height: 16),
        AppButton(
          isLoading: isSaving,
          onPressed: batches.isEmpty ? null : _submit,
          child: Text(
            _seat == null
                ? 'Choose a seat'
                : (selectedBatchName.isEmpty
                      ? 'Move to ${_seat!.label}'
                      : 'Move to ${_seat!.label} • $selectedBatchName'),
          ),
        ),
      ],
    );
  }
}
