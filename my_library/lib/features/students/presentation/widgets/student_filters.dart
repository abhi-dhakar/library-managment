import 'package:flutter/material.dart';

import 'package:my_library/core/widgets/app_dropdown.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/students/domain/student_filters.dart';

/// Search + batch / seat / status filters of the students screen (Phase 2.5).
///
/// `query` matches a name (any part of it) or a mobile number; the three
/// dropdowns narrow the list further and are combined with AND.
class StudentFilters extends StatelessWidget {
  const StudentFilters({
    super.key,
    required this.batches,
    required this.seatOptions,
    required this.selectedBatchId,
    required this.selectedSeatId,
    required this.selectedStatus,
    required this.onQueryChanged,
    required this.onBatchChanged,
    required this.onSeatChanged,
    required this.onStatusChanged,
  });

  final List<BatchModel> batches;
  final List<SeatOption> seatOptions;
  final String? selectedBatchId;
  final String? selectedSeatId;

  /// `'active'` | `'inactive'` | null.
  final String? selectedStatus;

  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String?> onBatchChanged;
  final ValueChanged<String?> onSeatChanged;
  final ValueChanged<String?> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final batchIds = batches.map((batch) => batch.id).toSet();
    final seatIds = seatOptions.map((option) => option.id).toSet();
    // Never hand a dropdown a value it has no item for (Flutter asserts), e.g.
    // after a seat is disabled or a batch is deleted.
    final safeBatchId = selectedBatchId != null &&
            batchIds.contains(selectedBatchId)
        ? selectedBatchId
        : null;
    final safeSeatId = selectedSeatId != null && seatIds.contains(selectedSeatId)
        ? selectedSeatId
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Search students',
          hint: 'Name or mobile number',
          prefixIcon: Icons.search_rounded,
          onChanged: onQueryChanged,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AppDropdown<String?>(
                label: 'Batch',
                icon: Icons.schedule_rounded,
                value: safeBatchId,
                hint: 'All batches',
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All batches'),
                  ),
                  for (final batch in batches)
                    DropdownMenuItem<String?>(
                      value: batch.id,
                      child: Text(
                        batch.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: onBatchChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppDropdown<String?>(
                label: 'Seat',
                icon: Icons.chair_alt_rounded,
                value: safeSeatId,
                hint: 'All seats',
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All seats'),
                  ),
                  for (final option in seatOptions)
                    DropdownMenuItem<String?>(
                      value: option.id,
                      child: Text(
                        option.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: onSeatChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppDropdown<String?>(
          label: 'Status',
          icon: Icons.person_rounded,
          value: selectedStatus,
          hint: 'Active and inactive',
          items: const [
            DropdownMenuItem<String?>(
              value: null,
              child: Text('Active and inactive'),
            ),
            DropdownMenuItem<String?>(
              value: 'active',
              child: Text('Active only'),
            ),
            DropdownMenuItem<String?>(
              value: 'inactive',
              child: Text('Inactive only'),
            ),
          ],
          onChanged: onStatusChanged,
        ),
      ],
    );
  }
}
