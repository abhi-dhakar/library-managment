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
import 'package:my_library/features/seats/presentation/widgets/seat_status_chip.dart';

// ─── View mode ───────────────────────────────────────────────────────────────
enum _ViewMode { grid, list }

/// Seat management with grid (matrix) and list views (Phase 2.3).
class SeatsPage extends ConsumerStatefulWidget {
  const SeatsPage({super.key});

  @override
  ConsumerState<SeatsPage> createState() => _SeatsPageState();
}

class _SeatsPageState extends ConsumerState<SeatsPage> {
  String? _batchFilter;
  SeatStatus? _statusFilter;
  String _query = '';
  bool _searchOpen = false;
  _ViewMode _viewMode = _ViewMode.grid; // ← grid by default

  List<SeatModel> _apply(List<SeatModel> seats) {
    return seats
        .where((seat) => seat.matchesBatch(_batchFilter))
        .where((seat) => seat.matchesStatus(_statusFilter))
        .where((seat) => seat.matchesSearch(_query))
        .toList();
  }

  // ── helpers ──────────────────────────────────────────────────────────
  Color _statusColor(SeatStatus status, ThemeData theme) {
    switch (status) {
      case SeatStatus.available:
        return Colors.green;
      case SeatStatus.occupied:
        return theme.colorScheme.primary;
      case SeatStatus.disabled:
        return theme.colorScheme.outline;
    }
  }

  IconData _statusIcon(SeatStatus status) {
    switch (status) {
      case SeatStatus.available:
        return Icons.chair_rounded;
      case SeatStatus.occupied:
        return Icons.person_rounded;
      case SeatStatus.disabled:
        return Icons.block_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final matrixState = ref.watch(seatMatrixProvider);
    final batches = ref.watch(batchesProvider).items;
    final seats = _apply(matrixState.seats);
    final summary = matrixState.summary;

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                autofocus: true,
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: 'Search seats',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              )
            : const Text('Seats'),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Close search' : 'Search seats',
            icon: Icon(
              _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            ),
            onPressed: () => setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) _query = '';
            }),
          ),
          // ── View-mode toggle ──────────────────────────────────────
          IconButton(
            tooltip: _viewMode == _ViewMode.grid
                ? 'Switch to list'
                : 'Switch to grid',
            icon: Icon(
              _viewMode == _ViewMode.grid
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
            ),
            onPressed: () => setState(
              () => _viewMode = _viewMode == _ViewMode.grid
                  ? _ViewMode.list
                  : _ViewMode.grid,
            ),
          ),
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
        onPressed: () =>
            SeatFormSheet.show(context, initialBatchId: _batchFilter),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add seat'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Batch pills ──────────────────────────────────────────
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 0,
                ),
                itemCount: batches.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Center(
                      child: ChoiceChip(
                        label: const Text('All batches'),
                        labelPadding: EdgeInsets.zero,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        visualDensity: VisualDensity.standard,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        shape: const StadiumBorder(),
                        selected: _batchFilter == null,
                        onSelected: (_) => setState(() => _batchFilter = null),
                      ),
                    );
                  }
                  final batch = batches[index - 1];
                  final selected = _batchFilter == batch.id;
                  return Center(
                    child: ChoiceChip(
                      label: Text(batch.name),
                      labelPadding: EdgeInsets.zero,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.standard,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      shape: const StadiumBorder(),
                      selected: selected,
                      onSelected: (_) => setState(
                        () => _batchFilter = selected ? null : batch.id,
                      ),
                    ),
                  );
                },
              ),
            ),

            // ── Status pills ─────────────────────────────────────────
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 0,
                ),
                children: [
                  _StatusFilterChip(
                    label: 'All',
                    icon: Icons.select_all_rounded,
                    selected: _statusFilter == null,
                    color: cs.primary,
                    onTap: () => setState(() => _statusFilter = null),
                  ),
                  const SizedBox(width: 8),
                  _StatusFilterChip(
                    label: 'Available',
                    icon: Icons.chair_rounded,
                    selected: _statusFilter == SeatStatus.available,
                    color: Colors.green,
                    onTap: () => setState(
                      () =>
                          _statusFilter = _statusFilter == SeatStatus.available
                          ? null
                          : SeatStatus.available,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusFilterChip(
                    label: 'Occupied',
                    icon: Icons.person_rounded,
                    selected: _statusFilter == SeatStatus.occupied,
                    color: cs.primary,
                    onTap: () => setState(
                      () => _statusFilter = _statusFilter == SeatStatus.occupied
                          ? null
                          : SeatStatus.occupied,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusFilterChip(
                    label: 'Disabled',
                    icon: Icons.block_rounded,
                    selected: _statusFilter == SeatStatus.disabled,
                    color: cs.outline,
                    onTap: () => setState(
                      () => _statusFilter = _statusFilter == SeatStatus.disabled
                          ? null
                          : SeatStatus.disabled,
                    ),
                  ),
                ],
              ),
            ),

            // ── Stats bar ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  _StatDot(
                    color: Colors.green,
                    count: summary.availableSeats,
                    label: 'Free',
                  ),
                  const SizedBox(width: 16),
                  _StatDot(
                    color: cs.primary,
                    count: summary.occupiedSeats,
                    label: 'Taken',
                  ),
                  const SizedBox(width: 16),
                  _StatDot(
                    color: cs.outline,
                    count: summary.disabledSeats,
                    label: 'Off',
                  ),
                  const Spacer(),
                  if (_batchFilter != null ||
                      _statusFilter != null ||
                      _query.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _batchFilter = null;
                        _statusFilter = null;
                        _query = '';
                      }),
                      icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                      label: const Text('Clear'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ),

            // ── Count ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Showing ${seats.length} of ${matrixState.seats.length} seats',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),

            // ── Grid or List ─────────────────────────────────────────
            Expanded(
              child: _viewMode == _ViewMode.grid
                  ? _buildGrid(context, matrixState, seats)
                  : _buildList(context, matrixState, seats),
            ),
          ],
        ),
      ),
    );
  }

  // ── Grid (matrix) view ──────────────────────────────────────────────
  Widget _buildGrid(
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
        subtitle: 'Try another batch, status or search term.',
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 100, // ← tile width adapts to screen
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.0, // ← square tiles
      ),
      itemCount: seats.length,
      itemBuilder: (context, index) {
        final seat = seats[index];
        return _SeatGridTile(
          seat: seat,
          statusColor: _statusColor(seat.status, Theme.of(context)),
          statusIcon: _statusIcon(seat.status),
        );
      },
    );
  }

  // ── List view (kept as fallback) ────────────────────────────────────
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
        subtitle: 'Try another batch, status or search term.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      itemCount: seats.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final seat = seats[index];
        return _SeatCard(
          seat: seat,
          statusColor: _statusColor(seat.status, Theme.of(context)),
          statusIcon: _statusIcon(seat.status),
        );
      },
    );
  }
}

// ─── Private widgets ────────────────────────────────────────────────────────

/// Compact grid tile that looks like a seat on a floor plan.
class _SeatGridTile extends StatelessWidget {
  const _SeatGridTile({
    required this.seat,
    required this.statusColor,
    required this.statusIcon,
  });

  final SeatModel seat;
  final Color statusColor;
  final IconData statusIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isOccupied = seat.status == SeatStatus.occupied;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: statusColor.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: statusColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: InkWell(
        onTap: () => SeatDetailsSheet.show(context, seat.id),
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            // ── Centered content ──
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, color: statusColor, size: 22),
                  const SizedBox(height: 4),
                  Text(
                    seat.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                  if (isOccupied && seat.occupantSummary.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        seat.occupantSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ),
                ],
              ),
            ),

          ],
        ),
      ),
    );
  }
}

/// Compact status filter chip with an icon and color accent.
class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FilterChip(
      avatar: Icon(icon, size: 16, color: selected ? Colors.white : color),
      label: Text(label),
      labelPadding: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      shape: const StadiumBorder(),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: color,
      checkmarkColor: Colors.white,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        color: selected ? Colors.white : theme.colorScheme.onSurfaceVariant,
        fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
      ),
      side: BorderSide(
        color: selected ? color : theme.colorScheme.outlineVariant,
      ),
    );
  }
}

/// A colored dot + count + label for the stats bar.
class _StatDot extends StatelessWidget {
  const _StatDot({
    required this.color,
    required this.count,
    required this.label,
  });

  final Color color;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$count',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Enhanced seat card (list view) with a colored leading avatar.
class _SeatCard extends StatelessWidget {
  const _SeatCard({
    required this.seat,
    required this.statusColor,
    required this.statusIcon,
  });

  final SeatModel seat;
  final Color statusColor;
  final IconData statusIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final subtitleText = seat.allocations.isEmpty
        ? (seat.batchName ?? 'Any batch')
        : '${seat.batchName ?? 'Any batch'}  •  ${seat.occupantSummary}';

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cs.outlineVariant, width: 0.6),
      ),
      child: InkWell(
        onTap: () => SeatDetailsSheet.show(context, seat.id),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(statusIcon, color: statusColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      seat.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SeatStatusChip(status: seat.status, dense: true),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                color: cs.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
