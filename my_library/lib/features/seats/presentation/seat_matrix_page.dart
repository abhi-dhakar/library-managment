import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/core/widgets/stat_card.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';
import 'package:my_library/features/seats/presentation/seat_details_sheet.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_filters.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_legend.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_tile.dart';

/// Seat matrix (Phase 2.4).
///
/// A grid of every seat with its number and state, filterable by batch and
/// state, with a legend (states are labelled, never colour alone). Tapping a
/// seat opens its allocation details and the validated actions; the grid is
/// re-read after every successful change.
class SeatMatrixPage extends ConsumerStatefulWidget {
  const SeatMatrixPage({super.key});

  @override
  ConsumerState<SeatMatrixPage> createState() => _SeatMatrixPageState();
}

class _SeatMatrixPageState extends ConsumerState<SeatMatrixPage> {
  String? _batchFilter;
  SeatStatus? _statusFilter;

  List<SeatModel> _apply(List<SeatModel> seats) {
    return seats
        .where((seat) => seat.matchesBatch(_batchFilter))
        .where((seat) => seat.matchesStatus(_statusFilter))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final matrixState = ref.watch(seatMatrixProvider);
    final batches = ref.watch(batchesProvider).items;
    final seats = _apply(matrixState.seats);
    final summary = matrixState.matrix.summaryFor(seats);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Seat matrix'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: matrixState.isLoading
                ? null
                : () => ref.read(seatMatrixProvider.notifier).load(),
          ),
        ],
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
                onBatchChanged: (value) =>
                    setState(() => _batchFilter = value),
                onStatusChanged: (value) =>
                    setState(() => _statusFilter = value),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SeatStatusLegend(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: StatCard(
                      label: 'Occupied',
                      value: '${summary.occupiedSeats}',
                      icon: SeatStatusStyle.occupied.icon,
                      color: SeatStatusStyle.occupied.color,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatCard(
                      label: 'Available',
                      value: '${summary.availableSeats}',
                      icon: SeatStatusStyle.available.icon,
                      color: SeatStatusStyle.available.color,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatCard(
                      label: 'Disabled',
                      value: '${summary.disabledSeats}',
                      icon: SeatStatusStyle.disabled.icon,
                      color: SeatStatusStyle.disabled.color,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildGrid(context, matrixState, seats)),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(
    BuildContext context,
    SeatMatrixState matrixState,
    List<SeatModel> seats,
  ) {
    if (matrixState.isLoading && !matrixState.hasLoaded) {
      return const LoadingState(message: 'Loading the seat matrix…');
    }
    if (matrixState.error != null && matrixState.seats.isEmpty) {
      return ErrorState(
        message: matrixState.error!.userMessage,
        onRetry: () => ref.read(seatMatrixProvider.notifier).load(),
      );
    }
    if (matrixState.seats.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(seatMatrixProvider.notifier).load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 60),
            EmptyState(
              icon: Icons.grid_view_rounded,
              title: 'No seats yet',
              subtitle:
                  'Add seats from the Seats screen — individually or in bulk — '
                  'and they will appear here as a grid.',
            ),
          ],
        ),
      );
    }
    if (seats.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(seatMatrixProvider.notifier).load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 60),
            EmptyState(
              icon: Icons.filter_alt_off_rounded,
              title: 'No seat matches these filters',
              subtitle: 'Try another batch or state.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(seatMatrixProvider.notifier).load(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 96).floor().clamp(3, 5).toInt();
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            physics: const AlwaysScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.15,
            ),
            itemCount: seats.length,
            itemBuilder: (context, index) {
              final seat = seats[index];
              return SeatTile(
                seat: seat,
                onTap: () => SeatDetailsSheet.show(context, seat.id),
              );
            },
          );
        },
      ),
    );
  }
}
