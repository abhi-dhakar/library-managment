import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';
import 'package:my_library/features/seats/presentation/bulk_generate_seats_sheet.dart';
import 'package:my_library/features/seats/presentation/seat_details_sheet.dart';
import 'package:my_library/features/seats/presentation/seat_form_sheet.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_filters.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_chip.dart';

/// Seat management as a list (Phase 2.3): create, bulk generate, edit, enable
/// or disable seats, see who is on each one, and open a seat to allocate,
/// transfer or release it.
class SeatsPage extends ConsumerStatefulWidget {
  const SeatsPage({super.key});

  @override
  ConsumerState<SeatsPage> createState() => _SeatsPageState();
}

class _SeatsPageState extends ConsumerState<SeatsPage> {
  String? _batchFilter;
  SeatStatus? _statusFilter;
  String _query = '';

  List<SeatModel> _apply(List<SeatModel> seats) {
    return seats
        .where((seat) => seat.matchesBatch(_batchFilter))
        .where((seat) => seat.matchesStatus(_statusFilter))
        .where((seat) => seat.matchesSearch(_query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matrixState = ref.watch(seatMatrixProvider);
    final batches = ref.watch(batchesProvider).items;
    final seats = _apply(matrixState.seats);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Seats'),
        actions: [
          IconButton(
            tooltip: 'Generate seats in bulk',
            icon: const Icon(Icons.grid_on_rounded),
            onPressed: () => BulkGenerateSeatsSheet.show(
              context,
              initialBatchId: _batchFilter,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: matrixState.isLoading
                ? null
                : () => ref.read(seatMatrixProvider.notifier).load(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => SeatFormSheet.show(
          context,
          initialBatchId: _batchFilter,
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add seat'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SeatFilters(
                batches: batches,
                selectedBatchId: _batchFilter,
                selectedStatus: _statusFilter,
                onSearchChanged: (value) => setState(() => _query = value),
                onBatchChanged: (value) =>
                    setState(() => _batchFilter = value),
                onStatusChanged: (value) =>
                    setState(() => _statusFilter = value),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                '${seats.length} of ${matrixState.seats.length} seats  •  '
                '${matrixState.summary.occupiedSeats} occupied  •  '
                '${matrixState.summary.availableSeats} available  •  '
                '${matrixState.summary.disabledSeats} disabled',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(child: _buildList(context, matrixState, seats)),
          ],
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    SeatMatrixState matrixState,
    List<SeatModel> seats,
  ) {
    if (matrixState.isLoading && !matrixState.hasLoaded) {
      return const LoadingState(message: 'Loading seats…');
    }
    if (matrixState.error != null && matrixState.seats.isEmpty) {
      return ErrorState(
        message: matrixState.error!.userMessage,
        onRetry: () => ref.read(seatMatrixProvider.notifier).load(),
      );
    }
    if (matrixState.seats.isEmpty) {
      return EmptyState(
        icon: Icons.chair_alt_rounded,
        title: 'No seats yet',
        subtitle:
            'Add seats one by one, or generate them in bulk with a prefix '
            'such as A-01 … A-40.',
        action: FilledButton.icon(
          onPressed: () => BulkGenerateSeatsSheet.show(context),
          icon: const Icon(Icons.grid_on_rounded),
          label: const Text('Generate seats'),
        ),
      );
    }
    if (seats.isEmpty) {
      return const EmptyState(
        icon: Icons.filter_alt_off_rounded,
        title: 'No seat matches these filters',
        subtitle: 'Try another batch, state or search term.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      itemCount: seats.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final seat = seats[index];
        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            onTap: () => SeatDetailsSheet.show(context, seat.id),
            title: Text(seat.label),
            subtitle: Text(
              seat.allocations.isEmpty
                  ? (seat.batchName ?? 'Any batch')
                  : seat.occupantSummary,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SeatStatusChip(status: seat.status, dense: true),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        );
      },
    );
  }
}
