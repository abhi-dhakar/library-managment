import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/features/seats/domain/seat_allocation_model.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';

/// Move a student from their current seat to another seat in the same batch
/// (Phase 2.3 "transfer a seat").
///
/// Only seats that are enabled, free in that batch and not restricted to a
/// different batch are offered. The backend performs the release and the new
/// allocation in one transaction, so the history keeps both rows.
class SeatTransferSheet extends ConsumerStatefulWidget {
  const SeatTransferSheet({
    super.key,
    required this.allocation,
    required this.currentSeatLabel,
  });

  final SeatAllocationModel allocation;
  final String currentSeatLabel;

  static Future<bool> show(
    BuildContext context, {
    required SeatAllocationModel allocation,
    required String currentSeatLabel,
  }) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SeatTransferSheet(
        allocation: allocation,
        currentSeatLabel: currentSeatLabel,
      ),
    );
    return done ?? false;
  }

  @override
  ConsumerState<SeatTransferSheet> createState() => _SeatTransferSheetState();
}

class _SeatTransferSheetState extends ConsumerState<SeatTransferSheet> {
  SeatModel? _target;
  String _query = '';

  List<SeatModel> _candidates(List<SeatModel> seats) {
    final batchId = widget.allocation.batchId;
    return seats
        .where(
          (seat) =>
              seat.isActive &&
              seat.allowsBatch(batchId) &&
              seat.allocationFor(batchId) == null,
        )
        .where((seat) => seat.matchesSearch(_query))
        .toList();
  }

  Future<void> _submit() async {
    final target = _target;
    if (target == null) {
      AppSnackBar.showError(context, 'Choose the new seat.');
      return;
    }

    final done = await ref
        .read(seatMatrixProvider.notifier)
        .transfer(
          allocationId: widget.allocation.id,
          newSeatId: target.id,
        );
    if (!mounted) return;

    if (done) {
      AppSnackBar.show(
        context,
        '${widget.allocation.studentName} moved from '
        '${widget.currentSeatLabel} to ${target.label}.',
      );
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(seatMatrixProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not transfer the seat.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      seatMatrixProvider.select((state) => state.isSaving),
    );
    final seats = ref.watch(seatMatrixProvider).seats;
    final candidates = _candidates(seats);

    return AppBottomSheet(
      title: 'Move ${widget.allocation.studentName}',
      subtitle:
          'Currently on seat ${widget.currentSeatLabel} in '
          '${widget.allocation.batchName}. Only free seats in that batch are '
          'listed.',
      children: [
        AppTextField(
          label: 'Find a seat',
          hint: 'Search by seat number',
          prefixIcon: Icons.search_rounded,
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 12),
        if (candidates.isEmpty)
          const EmptyState(
            icon: Icons.event_busy_rounded,
            title: 'No free seat in this batch',
            subtitle:
                'Free a seat, enable a disabled one, or move the student to '
                'another batch.',
          )
        else
          SizedBox(
            height: 260,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: candidates.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final seat = candidates[index];
                final isSelected = _target?.id == seat.id;
                return ListTile(
                  selected: isSelected,
                  onTap: () => setState(() => _target = seat),
                  leading: Icon(
                    isSelected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline,
                  ),
                  title: Text(
                    seat.label,
                    style: theme.textTheme.titleMedium,
                  ),
                  subtitle: Text(seat.batchName ?? 'Any batch'),
                  contentPadding: EdgeInsets.zero,
                );
              },
            ),
          ),
        const SizedBox(height: 16),
        AppButton(
          isLoading: isSaving,
          onPressed: _submit,
          child: const Text('Move to this seat'),
        ),
      ],
    );
  }
}
