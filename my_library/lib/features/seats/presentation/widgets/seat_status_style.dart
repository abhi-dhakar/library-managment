import 'package:flutter/material.dart';

import 'package:my_library/features/seats/domain/seat_model.dart';

/// Colour, label and icon for each [SeatStatus].
///
/// project.md 2.3: colours are allowed but every state must also carry a
/// readable label, and the matrix shows a legend. Colours are declared with
/// their alpha in ARGB so no deprecated `Color` helpers are needed.
class SeatStatusStyle {
  const SeatStatusStyle({
    required this.status,
    required this.label,
    required this.description,
    required this.color,
    required this.tileColor,
    required this.icon,
  });

  final SeatStatus status;
  final String label;
  final String description;

  /// Accent colour for labels, dots and icons.
  final Color color;

  /// Tile background colour (already translucent).
  final Color tileColor;

  final IconData icon;

  static const SeatStatusStyle available = SeatStatusStyle(
    status: SeatStatus.available,
    label: 'Available',
    description: 'No active allocation',
    color: Color(0xFF1B7F4C),
    tileColor: Color(0x1F1B7F4C),
    icon: Icons.event_available_rounded,
  );

  static const SeatStatusStyle occupied = SeatStatusStyle(
    status: SeatStatus.occupied,
    label: 'Occupied',
    description: 'Allocated to a student',
    color: Color(0xFF1F6F8B),
    tileColor: Color(0x241F6F8B),
    icon: Icons.person_rounded,
  );

  static const SeatStatusStyle disabled = SeatStatusStyle(
    status: SeatStatus.disabled,
    label: 'Disabled',
    description: 'Not available for allocation',
    color: Color(0xFF7A8288),
    tileColor: Color(0x1F7A8288),
    icon: Icons.block_rounded,
  );

  static const List<SeatStatusStyle> all = <SeatStatusStyle>[
    available,
    occupied,
    disabled,
  ];

  static SeatStatusStyle of(SeatStatus status) {
    switch (status) {
      case SeatStatus.available:
        return available;
      case SeatStatus.occupied:
        return occupied;
      case SeatStatus.disabled:
        return disabled;
    }
  }
}
