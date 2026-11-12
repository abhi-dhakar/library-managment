import 'package:flutter/material.dart';

import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';

/// One cell of the seat matrix grid.
///
/// Shows the seat number, its state as text (not colour alone) and a badge when
/// the seat is restricted to a single batch.
class SeatTile extends StatelessWidget {
  const SeatTile({super.key, required this.seat, required this.onTap});

  final SeatModel seat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = SeatStatusStyle.of(seat.status);

    return Semantics(
      button: true,
      label: 'Seat ${seat.label}, ${style.label}',
      child: Material(
        color: style.tileColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: style.color),
            ),
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  seat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: style.color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  style.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (seat.allocations.length > 1) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${seat.allocations.length} batches',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: style.color,
                    ),
                  ),
                ],
                if (seat.batchName != null) ...[
                  const SizedBox(height: 2),
                  Icon(Icons.lock_outline_rounded, size: 12, color: style.color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
