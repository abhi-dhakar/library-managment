import 'package:flutter/material.dart';

import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';

/// Compact "dot + label" badge for a seat's current state.
class SeatStatusChip extends StatelessWidget {
  const SeatStatusChip({super.key, required this.status, this.dense = false});

  final SeatStatus status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final style = SeatStatusStyle.of(status);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: style.color,
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(width: dense ? 4 : 6),
        Text(
          style.label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: style.color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
