import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_dialogs.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/features/seats/domain/seat_allocation_model.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';
import 'package:my_library/features/seats/presentation/seat_allocation_sheet.dart';
import 'package:my_library/features/seats/presentation/seat_form_sheet.dart';
import 'package:my_library/features/seats/presentation/seat_transfer_sheet.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_chip.dart';

/// Everything about one seat: who is using it, in which batch, since when —
/// and the validated actions (allocate, transfer, release, edit, enable or
/// disable). Phase 2.4.
///
/// The sheet reads the seat from [seatMatrixProvider], so it refreshes itself
/// after every successful change.
class SeatDetailsSheet extends ConsumerStatefulWidget {
  const SeatDetailsSheet({super.key, required this.seatId});

  final String seatId;

  static Future<void> show(BuildContext context, String seatId) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SeatDetailsSheet(seatId: seatId),
    );
  }

  @override
  ConsumerState<SeatDetailsSheet> createState() => _SeatDetailsSheetState();
}

class _SeatDetailsSheetState extends ConsumerState<SeatDetailsSheet> {
  SeatModel? _seatById(List<SeatModel> seats) {
    for (final seat in seats) {
      if (seat.id == widget.seatId) return seat;
    }
    return null;
  }

  Future<void> _allocate(SeatModel seat) async {
    await SeatAllocationSheet.show(context, seat);
  }

  Future<void> _transfer(SeatModel seat, SeatAllocationModel allocation) async {
    await SeatTransferSheet.show(
      context,
      allocation: allocation,
      currentSeatLabel: seat.label,
    );
  }

  Future<void> _release(SeatModel seat, SeatAllocationModel allocation) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Release seat ${seat.label}?',
      message:
          '${allocation.studentName} will lose this seat in '
          '${allocation.batchName}. The allocation stays in the history.',
      confirmLabel: 'Release',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    final done = await ref
        .read(seatMatrixProvider.notifier)
        .release(
          allocationId: allocation.id,
          reason: 'Released by owner',
        );
    if (!mounted) return;

    AppSnackBar.show(
      context,
      done
          ? 'Seat ${seat.label} released.'
          : (ref.read(seatMatrixProvider).error?.userMessage ??
                'Could not release the seat.'),
    );
  }

  Future<void> _toggle(SeatModel seat) async {
    if (seat.isActive && seat.allocations.isNotEmpty) {
      final confirmed = await AppDialogs.confirm(
        context,
        title: 'Disable seat ${seat.label}?',
        message:
            'The seat keeps its ${seat.allocations.length} active '
            'allocation(s), but no new student can be allocated to it.',
        confirmLabel: 'Disable seat',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    final done = await ref
        .read(seatMatrixProvider.notifier)
        .setActive(seat, !seat.isActive);
    if (!mounted) return;

    AppSnackBar.show(
      context,
      done
          ? (seat.isActive
                ? 'Seat ${seat.label} disabled.'
                : 'Seat ${seat.label} enabled.')
          : (ref.read(seatMatrixProvider).error?.userMessage ??
                'Could not change the seat.'),
    );
  }

  Future<void> _edit(SeatModel seat) async {
    await SeatFormSheet.show(context, seat: seat);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seat = _seatById(ref.watch(seatMatrixProvider).seats);

    if (seat == null) {
      return const AppBottomSheet(
        title: 'Seat not found',
        children: <Widget>[
          Text('This seat is no longer in the list. Pull to refresh.'),
        ],
      );
    }

    return AppBottomSheet(
      title: 'Seat ${seat.label}',
      subtitle: seat.batchName == null
          ? 'Usable by every batch'
          : 'Reserved for ${seat.batchName}',
      children: [
        Row(
          children: [
            SeatStatusChip(status: seat.status),
            const Spacer(),
            Text(
              seat.isActive
                  ? '${seat.allocations.length} active allocation(s)'
                  : 'Disabled',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (seat.notes.isNotEmpty) ...[
          Text(seat.notes, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
        ],
        Text('Allocations', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        if (seat.allocations.isEmpty)
          Text(
            seat.isActive
                ? 'No student is using this seat right now.'
                : 'Enable the seat before allocating it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          ...seat.allocations.map(
            (allocation) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(allocation.studentName),
                subtitle: Text(
                  '${allocation.studentMobile}\n'
                  '${allocation.batchLabel}\n'
                  'Since ${allocation.startedOn == null ? '—' : DateFormat.yMMMd().format(allocation.startedOn!)}',
                ),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (action) {
                    if (action == 'transfer') {
                      _transfer(seat, allocation);
                    } else if (action == 'release') {
                      _release(seat, allocation);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem<String>(
                      value: 'transfer',
                      child: Text('Move to another seat'),
                    ),
                    PopupMenuItem<String>(
                      value: 'release',
                      child: Text('Release seat'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        if (seat.isActive)
          FilledButton.icon(
            onPressed: () => _allocate(seat),
            icon: const Icon(Icons.person_add_alt_rounded),
            label: const Text('Allocate this seat'),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _edit(seat),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _toggle(seat),
                icon: Icon(
                  seat.isActive
                      ? Icons.block_rounded
                      : Icons.check_circle_outline_rounded,
                ),
                label: Text(seat.isActive ? 'Disable' : 'Enable'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
