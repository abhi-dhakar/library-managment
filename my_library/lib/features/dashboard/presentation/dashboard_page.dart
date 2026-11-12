import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/app/router/app_router.dart';
import 'package:my_library/core/utils/money_format.dart';
import 'package:my_library/core/widgets/app_dialogs.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/core/widgets/stat_card.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/dashboard/domain/library_overview.dart';
import 'package:my_library/features/dashboard/domain/overview_provider.dart';
import 'package:my_library/features/fees/domain/fee_provider.dart';
import 'package:my_library/features/fees/domain/fee_record.dart';
import 'package:my_library/features/library_profile/domain/library_profile_provider.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';
import 'package:my_library/features/students/presentation/student_details_sheet.dart';

/// Owner dashboard (Phase 2.6): library identity, seat occupancy, student
/// counts and per-batch counts — all from the single `library_overview()` RPC,
/// plus quick links to the students, seat matrix, seats, batches and profile.
///
/// Count semantics (stated on the screen, and in the migration):
///  * seats are counted per physical seat;
///  * students are counted as **unique student records** by status;
///  * a batch reports both active allocations (student+seat+batch pairs, so a
///    student in two batches counts twice) and assigned students (unique
///    active students whose home batch is that one).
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

  void _refresh(WidgetRef ref) {
    ref.invalidate(feeOverviewProvider);
    ref.read(libraryOverviewProvider.notifier).load();
    ref.read(libraryProfileProvider.notifier).load();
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
    final overviewState = ref.watch(libraryOverviewProvider);
    final overview = overviewState.overview;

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
            onPressed: overviewState.isLoading
                ? null
                : () => _refresh(ref),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _signOut(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => _refresh(ref),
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
              _OverviewSection(state: overviewState),
              const SizedBox(height: 16),
              _FeeDashboardCards(state: ref.watch(feeOverviewProvider)),
              const SizedBox(height: 16),
              Text('Quick actions', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _QuickAction(
                    icon: Icons.people_alt_rounded,
                    label: 'Students',
                    onTap: () => context.push(AppRoutes.students),
                  ),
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
                    icon: Icons.currency_rupee_rounded,
                    label: 'Fees & payments',
                    onTap: () => context.push(AppRoutes.fees),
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
                batches: overview.batches,
                isLoading: overviewState.isLoading && !overviewState.hasLoaded,
              ),
              const SizedBox(height: 16),
              Text('Recently added', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              _RecentStudents(students: overview.recentStudents),
              const SizedBox(height: 12),
              _CountSemanticsNote(
                activeAllocations: overview.activeAllocations,
                activeStudents: overview.students.active,
              ),
              const SizedBox(height: 24),
            ],
          ),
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

/// Fee collections and dues are kept separate from the library overview RPC.
class _FeeDashboardCards extends StatelessWidget {
  const _FeeDashboardCards({required this.state});
  final AsyncValue<FeeOverview> state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Fee summary', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 8),
      state.when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => const Text('Fee summary is unavailable right now.'),
        data: (fees) => Wrap(spacing: 10, runSpacing: 10, children: [
          _feeStat(context, 'Today collected', fees.today, Icons.today),
          _feeStat(context, 'This month', fees.month, Icons.calendar_month),
          _feeStat(context, 'Pending dues', fees.pending, Icons.pending_actions, theme.colorScheme.error),
          SizedBox(width: (MediaQuery.sizeOf(context).width - 42) / 2,
            child: StatCard(label: 'Students with dues', value: '${fees.studentsPending}', icon: Icons.people_alt_rounded)),
        ]),
      ),
    ]);
  }

  Widget _feeStat(BuildContext context, String label, double value, IconData icon, [Color? color]) =>
      SizedBox(width: (MediaQuery.sizeOf(context).width - 42) / 2,
        child: StatCard(label: label, value: MoneyFormat.amount(value), icon: icon, color: color));
}

/// Seat and student counts, or the loading/error state of the overview call.
class _OverviewSection extends ConsumerWidget {
  const _OverviewSection({required this.state});

  final OverviewState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    if (state.isLoading && !state.hasLoaded) {
      return const SizedBox(
        height: 200,
        child: LoadingState(message: 'Loading your library…'),
      );
    }
    if (state.error != null && !state.hasLoaded) {
      return ErrorState(
        message: state.error!.userMessage,
        onRetry: () => ref.read(libraryOverviewProvider.notifier).load(),
      );
    }

    final overview = state.overview;
    final seats = overview.seats;
    final students = overview.students;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Seats today', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: StatCard(
                label: 'Total seats',
                value: '${seats.total}',
                icon: Icons.chair_alt_rounded,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                label: 'Occupied',
                value: '${seats.occupied}',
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
                value: '${seats.available}',
                icon: SeatStatusStyle.available.icon,
                color: SeatStatusStyle.available.color,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                label: 'Disabled',
                value: '${seats.disabled}',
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
            value: seats.occupancyRatio,
            minHeight: 8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${seats.occupancyPercent}% of enabled seats occupied',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Text('Students', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: StatCard(
                label: 'Active students',
                value: '${students.active}',
                icon: Icons.person_rounded,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                label: 'Inactive students',
                value: '${students.inactive}',
                icon: Icons.person_off_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: StatCard(
                label: 'Seats in use',
                value: '${overview.activeAllocations}',
                icon: Icons.event_seat_rounded,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                label: 'Total students',
                value: '${students.total}',
                icon: Icons.groups_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Batch names, timings and their two counts.
class _BatchOverview extends StatelessWidget {
  const _BatchOverview({required this.batches, required this.isLoading});

  final List<BatchCounts> batches;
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
            subtitle: Text(
              '${batch.timeRangeLabel}  •  ${batch.capacityLabel}',
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${batch.activeAllocations}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                Text(
                  'seats in use',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// The last five students added, tappable to open the profile.
class _RecentStudents extends StatelessWidget {
  const _RecentStudents({required this.students});

  final List<RecentStudent> students;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (students.isEmpty) {
      return Text(
        'No students yet. Add your first one from the Students screen.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      children: students.map((student) {
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            dense: true,
            onTap: () => StudentDetailsSheet.show(context, student.id),
            leading: Icon(
              student.isActive
                  ? Icons.person_rounded
                  : Icons.person_off_rounded,
              color: theme.colorScheme.primary,
            ),
            title: Text(student.fullName),
            subtitle: Text(student.mobile),
            trailing: Text(
              student.isActive ? 'Active' : 'Inactive',
              style: theme.textTheme.labelMedium?.copyWith(
                color: student.isActive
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

/// States the counting rules on the screen, so the owner is never left
/// guessing whether "20 students" means people or seats (project.md 2.6).
class _CountSemanticsNote extends StatelessWidget {
  const _CountSemanticsNote({
    required this.activeAllocations,
    required this.activeStudents,
  });

  final int activeAllocations;
  final int activeStudents;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final differs = activeAllocations != activeStudents;

    return Card(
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
                differs
                    ? 'How these counts work: students are counted once each, '
                          'while a seat in use is counted per batch. '
                          '$activeStudents active student(s) currently hold '
                          '$activeAllocations seat(s), because a student can '
                          'sit in more than one batch.'
                    : 'How these counts work: students are counted once each, '
                          'while seats in use are counted per batch. Today the '
                          'two are the same, so every active student holds '
                          'exactly one seat.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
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
