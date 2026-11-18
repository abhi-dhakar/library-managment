import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/students/domain/student_filters.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';
import 'package:my_library/features/students/presentation/student_details_sheet.dart';
import 'package:my_library/features/students/presentation/student_form_sheet.dart';

/// Student management (Phase 2.5): add, view a profile, edit, search by name
/// or mobile, filter by batch / status, activate or deactivate, and
/// transfer to another batch or seat.
///
/// Departures are deactivations: a student is never deleted, so their seat
/// history (and the Phase 3 fee ledger) survives.
class StudentsPage extends ConsumerWidget {
  const StudentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(studentDirectoryProvider);
    final notifier = ref.read(studentDirectoryProvider.notifier);
    final batches = ref.watch(batchesProvider).items;
    final visible = state.visible;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: Row(
          children: [
            const Text('Students'),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: 'Search',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest,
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
                  onChanged: notifier.setQuery,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: state.isLoading ? null : notifier.load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => StudentFormSheet.show(context),
        icon: const Icon(Icons.person_add_alt_rounded),
        label: const Text('Add student'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: notifier.load,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              // ── Batch pills – horizontal scroll ──
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  itemCount: batches.length + 1, // +1 for "All"
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      final isSelected = state.batchFilter == null;
                      return Center(
                        child: SizedBox(
                          height: 36,
                          child: ChoiceChip(
                            label: const Center(child: Text('All')),
                            labelPadding: EdgeInsets.zero,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            visualDensity: VisualDensity.standard,
                            shape: const StadiumBorder(),
                            selected: isSelected,
                            onSelected: (_) => notifier.setBatchFilter(null),
                          ),
                        ),
                      );
                    }
                    final batch = batches[index - 1];
                    final isSelected = state.batchFilter == batch.id;
                    return Center(
                      child: SizedBox(
                        height: 36,
                        child: ChoiceChip(
                          label: Center(child: Text(batch.name)),
                          labelPadding: EdgeInsets.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          visualDensity: VisualDensity.standard,
                          shape: const StadiumBorder(),
                          selected: isSelected,
                          onSelected: (_) => notifier.setBatchFilter(
                            isSelected ? null : batch.id,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // ── Count row ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${visible.length} of ${state.students.length} '
                        'students  •  ${state.activeCount} active  •  '
                        '${state.inactiveCount} inactive',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (state.hasFilters)
                      TextButton(
                        onPressed: notifier.clearFilters,
                        child: const Text('Clear'),
                      ),
                  ],
                ),
              ),

              _buildList(context, ref, state, visible),
              const SizedBox(height: 96),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    WidgetRef ref,
    StudentDirectoryState state,
    List<StudentModel> visible,
  ) {
    if (state.isLoading && !state.hasLoaded) {
      return const SizedBox(
        height: 240,
        child: LoadingState(message: 'Loading students…'),
      );
    }
    if (state.error != null && state.students.isEmpty) {
      return ErrorState(
        message: state.error!.userMessage,
        onRetry: () => ref.read(studentDirectoryProvider.notifier).load(),
      );
    }
    if (state.students.isEmpty) {
      return SizedBox(
        height: 280,
        child: EmptyState(
          icon: Icons.people_outline_rounded,
          title: 'No students yet',
          subtitle:
              'Add your first student here, or add one straight from a seat '
              'in the seat matrix.',
          action: FilledButton.icon(
            onPressed: () => StudentFormSheet.show(context),
            icon: const Icon(Icons.person_add_alt_rounded),
            label: const Text('Add student'),
          ),
        ),
      );
    }
    if (visible.isEmpty) {
      return const SizedBox(
        height: 240,
        child: EmptyState(
          icon: Icons.filter_alt_off_rounded,
          title: 'No student matches these filters',
          subtitle: 'Try another batch or search term.',
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      itemCount: visible.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final student = visible[index];
        return _StudentTile(state: state, student: student);
      },
    );
  }
}

/// One row of the directory: name, seats, batch and status (fee removed).
class _StudentTile extends StatelessWidget {
  const _StudentTile({required this.state, required this.student});

  final StudentDirectoryState state;
  final StudentModel student;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seats = seatSummary(state.allocationsByStudent, student.id);

    // ── Fee label removed ──
    final subtitle = student.isActive
        ? seats
        : '${student.departureLabel}  •  $seats';

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: () => StudentDetailsSheet.show(context, student.id),
        leading: CircleAvatar(
          backgroundColor: student.isActive
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          child: Icon(
            student.isActive ? Icons.person_rounded : Icons.person_off_rounded,
            size: 20,
            color: student.isActive
                ? theme.colorScheme.onPrimaryContainer
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
        title: Text(student.fullName),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusChip(isActive: student.isActive),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

/// Active / inactive pill, matching the seat status chips in look.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isActive
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isActive
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        isActive ? 'Active' : 'Inactive',
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
