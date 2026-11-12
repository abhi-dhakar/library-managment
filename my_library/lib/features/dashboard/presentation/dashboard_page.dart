import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/app/router/app_router.dart';
import 'package:my_library/core/widgets/app_dialogs.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/core/widgets/stat_card.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/library_profile/domain/library_profile_provider.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';

/// Owner dashboard (Phase 2): library identity, seat occupancy and quick links
/// to the seat matrix, seat list, batches and the library profile.
///
/// Student and fee summaries arrive with Phase 2.5 / Phase 3.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in with Google again to continue.',
      confirmLabel: 'Sign out',
      isDestructive: true,
    );
    if (!confirmed) return;
    await ref.read(authProvider.notifier).signOut();
  }

  String _greeting(DateTime now) {
    if (now.hour < 12) return 'Good morning';
    if (now.hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final member = ref.watch(currentMemberProvider);
    final profile = ref.watch(libraryProfileProvider).profile;
    final matrixState = ref.watch(seatMatrixProvider);
    final batchesState = ref.watch(batchesProvider);

    final libraryName = profile?.name.isNotEmpty == true
        ? profile!.name
        : (member?.libraryName ?? 'Your library');
    final ownerName = member?.fullName ?? '';
    final firstName = ownerName.trim().isEmpty
        ? 'there'
        : ownerName.trim().split(' ').first;

    return Scaffold(
      appBar: AppBar(
        title: Text(libraryName),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.read(seatMatrixProvider.notifier).load();
              ref.read(batchesProvider.notifier).load();
              ref.read(libraryProfileProvider.notifier).load();
            },
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _signOut(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${_greeting(DateTime.now())}, $firstName',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              _librarySubtitle(profile?.address ?? '', profile?.hoursLabel),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text('Seats today', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            _SeatSummarySection(state: matrixState),
            const SizedBox(height: 16),
            Text('Quick actions', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _QuickAction(
                  icon: Icons.grid_view_rounded,
                  label: 'Seat matrix',
                  onTap: () => context.push(AppRoutes.seatMatrix),
                ),
                _QuickAction(
                  icon: Icons.chair_alt_rounded,
                  label: 'Seats',
                  onTap: () => context.push(AppRoutes.seats),
                ),
                _QuickAction(
                  icon: Icons.schedule_rounded,
                  label: 'Batches',
                  onTap: () => context.push(AppRoutes.batches),
                ),
                _QuickAction(
                  icon: Icons.storefront_rounded,
                  label: 'Library profile',
                  onTap: () => context.push(AppRoutes.libraryProfile),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Batches', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            _BatchOverview(
              batches: batchesState.items,
              isLoading: batchesState.isLoading && !batchesState.hasLoaded,
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Students and fees arrive in Phase 2.5 and Phase 3. '
                        'You can already add a student from the seat '
                        'allocation sheet.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  String _librarySubtitle(String address, String? hoursLabel) {
    final parts = <String>[
      if (address.trim().isNotEmpty) address.trim(),
      if (hoursLabel != null && hoursLabel != 'Not set') 'Open $hoursLabel',
    ];
    return parts.isEmpty ? 'Study library' : parts.join('  •  ');
  }
}

/// Seat counts, or the loading/error state of the matrix call.
class _SeatSummarySection extends ConsumerWidget {
  const _SeatSummarySection({required this.state});

  final SeatMatrixState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    if (state.isLoading && !state.hasLoaded) {
      return const SizedBox(
        height: 120,
        child: LoadingState(message: 'Loading seats…'),
      );
    }
    if (state.error != null && state.seats.isEmpty) {
      return ErrorState(
        message: state.error!.userMessage,
        onRetry: () => ref.read(seatMatrixProvider.notifier).load(),
      );
    }

    final summary = state.summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: StatCard(
                label: 'Total seats',
                value: '${summary.totalSeats}',
                icon: Icons.chair_alt_rounded,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                label: 'Occupied',
                value: '${summary.occupiedSeats}',
                icon: SeatStatusStyle.occupied.icon,
                color: SeatStatusStyle.occupied.color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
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
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: summary.activeSeats == 0
                ? 0
                : summary.occupiedSeats / summary.activeSeats,
            minHeight: 8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${summary.occupancyPercent}% of enabled seats occupied  •  '
          '${summary.activeAllocations} active allocation(s)',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Batch names and timings at a glance.
class _BatchOverview extends StatelessWidget {
  const _BatchOverview({required this.batches, required this.isLoading});

  final List<BatchModel> batches;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (isLoading) {
      return const SizedBox(
        height: 60,
        child: LoadingState(message: 'Loading batches…'),
      );
    }
    if (batches.isEmpty) {
      return Text(
        'No batches yet. Create the time slots of your library to start '
        'allocating seats.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      children: batches.map((batch) {
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            dense: true,
            title: Text(batch.name),
            subtitle: Text('${batch.timeRangeLabel}  •  ${batch.durationLabel}'),
            trailing: Text(
              batch.isActive ? 'Active' : 'Inactive',
              style: theme.textTheme.labelMedium?.copyWith(
                color: batch.isActive
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Tappable shortcut tile.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      width: 104,
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
