import 'package:flutter/material.dart';

import 'package:my_library/features/seats/presentation/widgets/seat_status_style.dart';

/// Colour swatch + readable label for every seat state (project.md 2.4).
class SeatStatusLegend extends StatelessWidget {
  const SeatStatusLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: SeatStatusStyle.all.map((style) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: style.color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 6),
            Text(style.label, style: theme.textTheme.labelMedium),
          ],
        );
      }).toList(),
    );
  }
}
