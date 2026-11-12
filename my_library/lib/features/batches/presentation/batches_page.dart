import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/state/async_list_state.dart';
import 'package:my_library/core/widgets/app_dialogs.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/empty_state.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/batches/presentation/batch_form_sheet.dart';

/// Batch management (Phase 2.2).
///
/// Batches are fully configurable time slots — nothing is hardcoded to
/// "morning" or "evening". The screen states the seat-sharing policy because
/// it is the reason active batches may not overlap.
class BatchesPage extends ConsumerWidget {
  const BatchesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(batchesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Batches'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: state.isLoading
                ? null
                : () => ref.read(batchesProvider.notifier).load(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addBatch(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New batch'),
      ),
      body: SafeArea(child: _buildBody(context, ref, state)),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncListState<BatchModel> state,
  ) {
    final theme = Theme.of(context);

    if (state.isLoading && !state.hasLoaded) {
      return const LoadingState(message: 'Loading batches…');
    }
    if (state.error != null && state.items.isEmpty) {
      return ErrorState(
        message: state.error!.userMessage,
        onRetry: () => ref.read(batchesProvider.notifier).load(),
      );
    }
    if (state.items.isEmpty) {
      return EmptyState(
        icon: Icons.schedule_rounded,
        title: 'No batches yet',
        subtitle:
            'Create the time slots of your library, for example '
            'Morning 06:00-12:00 and Evening 14:00-22:00.',
        action: FilledButton.icon(
          onPressed: () => addBatch(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add your first batch'),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 12),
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
                    'Seats are shared between batches: one seat serves one '
                    'student per batch. Active batches therefore cannot '
                    'overlap in time.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ...state.items.map(
          (batch) => _BatchCard(
            batch: batch,
            onEdit: () => editBatch(context, batch),
            onDelete: () => deleteBatch(context, ref, batch),
            onToggle: (value) => toggleBatch(context, ref, batch, value),
          ),
        ),
        const SizedBox(height: 80),
      ],
    );
  }
}

/// One batch row: timings, seat limit, active switch and edit/delete actions.
class _BatchCard extends StatelessWidget {
  const _BatchCard({
    required this.batch,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  final BatchModel batch;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          ListTile(
            title: Text(batch.name, style: theme.textTheme.titleMedium),
            subtitle: Text(
              '${batch.timeRangeLabel}  •  ${batch.durationLabel}\n'
              '${batch.capacityLabel}',
            ),
            trailing: PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) {
                if (action == 'edit') onEdit();
                if (action == 'delete') onDelete();
              },
              itemBuilder: (context) => const [
                PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
                PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Text(
                  batch.isActive ? 'Active' : 'Inactive',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: batch.isActive
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Switch(value: batch.isActive, onChanged: onToggle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Actions (kept at library scope so the rows stay stateless widgets)
// ---------------------------------------------------------------------------

Future<void> addBatch(BuildContext context) async {
  await BatchFormSheet.show(context);
}

Future<void> editBatch(BuildContext context, BatchModel batch) async {
  await BatchFormSheet.show(context, batch: batch);
}

Future<void> toggleBatch(
  BuildContext context,
  WidgetRef ref,
  BatchModel batch,
  bool isActive,
) async {
  final done = await ref
      .read(batchesProvider.notifier)
      .setActive(batch, isActive);
  if (!context.mounted) return;
  if (done) return;

  final error = ref.read(batchesProvider).error;
  AppSnackBar.showError(
    context,
    error?.userMessage ?? 'Could not change the batch.',
  );
}

Future<void> deleteBatch(
  BuildContext context,
  WidgetRef ref,
  BatchModel batch,
) async {
  final confirmed = await AppDialogs.confirm(
    context,
    title: 'Delete "${batch.name}"?',
    message:
        'A batch that has seats or allocation history cannot be deleted — '
        'deactivate it instead.',
    confirmLabel: 'Delete',
    isDestructive: true,
  );
  if (!confirmed || !context.mounted) return;

  final done = await ref.read(batchesProvider.notifier).delete(batch.id);
  if (!context.mounted) return;

  if (done) {
    AppSnackBar.show(context, 'Batch "${batch.name}" deleted.');
    return;
  }
  final error = ref.read(batchesProvider).error;
  AppSnackBar.showError(
    context,
    error?.userMessage ?? 'Could not delete the batch.',
  );
}
