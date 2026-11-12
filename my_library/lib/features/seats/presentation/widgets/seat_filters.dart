import 'package:flutter/material.dart';

import 'package:my_library/core/widgets/app_dropdown.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';

/// Batch / status / search filters shared by the seat list and the seat matrix
/// (Phase 2.3 "filter seats by batch", 2.4 "filter by batch or seat status").
class SeatFilters extends StatelessWidget {
  const SeatFilters({
    super.key,
    required this.batches,
    required this.selectedBatchId,
    required this.selectedStatus,
    required this.onBatchChanged,
    required this.onStatusChanged,
    this.onSearchChanged,
  });

  final List<BatchModel> batches;
  final String? selectedBatchId;
  final SeatStatus? selectedStatus;
  final ValueChanged<String?> onBatchChanged;
  final ValueChanged<SeatStatus?> onStatusChanged;

  /// When provided, a search field for seat number / student name is shown.
  final ValueChanged<String>? onSearchChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final batchIds = batches.map((batch) => batch.id).toSet();
    // Never hand the dropdown a value it has no item for (Flutter asserts).
    final safeBatchId = selectedBatchId != null &&
            batchIds.contains(selectedBatchId)
        ? selectedBatchId
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onSearchChanged != null) ...[
          AppTextField(
            label: 'Search',
            hint: 'Seat number or student',
            prefixIcon: Icons.search_rounded,
            onChanged: onSearchChanged,
          ),
          const SizedBox(height: 12),
        ],
        AppDropdown<String?>(
          label: 'Batch',
          icon: Icons.schedule_rounded,
          value: safeBatchId,
          hint: 'All batches',
          items: <DropdownMenuItem<String?>>[
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All batches'),
            ),
            ...batches.map(
              (batch) => DropdownMenuItem<String?>(
                value: batch.id,
                child: Text(
                  '${batch.name} (${batch.timeRangeLabel})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          onChanged: onBatchChanged,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All states'),
              selected: selectedStatus == null,
              onSelected: (_) => onStatusChanged(null),
            ),
            ...SeatStatusStyle.all.map(
              (style) => ChoiceChip(
                label: Text(style.label),
                selected: selectedStatus == style.status,
                avatar: Icon(
                  style.icon,
                  size: 16,
                  color: selectedStatus == style.status
                      ? theme.colorScheme.onSecondaryContainer
                      : style.color,
                ),
                onSelected: (_) => onStatusChanged(style.status),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
