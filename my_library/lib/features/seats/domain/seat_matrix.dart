import 'package:equatable/equatable.dart';

import 'package:my_library/features/seats/domain/seat_model.dart';

/// Seat counts for one library, computed by the backend.
class SeatSummary extends Equatable {
  const SeatSummary({
    this.totalSeats = 0,
    this.activeSeats = 0,
    this.disabledSeats = 0,
    this.occupiedSeats = 0,
    this.availableSeats = 0,
    this.activeAllocations = 0,
  });

  final int totalSeats;
  final int activeSeats;
  final int disabledSeats;

  /// Seats with at least one active allocation (any batch).
  final int occupiedSeats;

  final int availableSeats;

  /// Active allocations, i.e. student+seat+batch pairs. Can exceed
  /// [occupiedSeats] because a seat is shared between batches.
  final int activeAllocations;

  /// Percentage of enabled seats that are occupied, 0 - 100.
  int get occupancyPercent =>
      activeSeats == 0 ? 0 : (occupiedSeats * 100 / activeSeats).round();

  factory SeatSummary.fromMap(Map<String, dynamic> map) {
    return SeatSummary(
      totalSeats: (map['total_seats'] as num?)?.toInt() ?? 0,
      activeSeats: (map['active_seats'] as num?)?.toInt() ?? 0,
      disabledSeats: (map['disabled_seats'] as num?)?.toInt() ?? 0,
      occupiedSeats: (map['occupied_seats'] as num?)?.toInt() ?? 0,
      availableSeats: (map['available_seats'] as num?)?.toInt() ?? 0,
      activeAllocations: (map['active_allocations'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
    totalSeats,
    activeSeats,
    disabledSeats,
    occupiedSeats,
    availableSeats,
    activeAllocations,
  ];
}

/// The payload of the `seat_matrix` RPC: every seat plus its active
/// allocations, and the counts the dashboard and matrix header show.
class SeatMatrix extends Equatable {
  const SeatMatrix({
    this.libraryId = '',
    this.summary = const SeatSummary(),
    this.seats = const [],
  });

  final String libraryId;
  final SeatSummary summary;
  final List<SeatModel> seats;

  factory SeatMatrix.fromMap(Map<String, dynamic> map) {
    final rawSeats = map['seats'];
    final rawSummary = map['summary'];
    return SeatMatrix(
      libraryId: (map['library_id'] ?? '') as String,
      summary: rawSummary is Map
          ? SeatSummary.fromMap(Map<String, dynamic>.from(rawSummary))
          : const SeatSummary(),
      seats: rawSeats is List
          ? rawSeats
                .whereType<Map>()
                .map((seat) => SeatModel.fromMap(Map<String, dynamic>.from(seat)))
                .toList()
          : const [],
    );
  }

  /// Counts recomputed for the seats currently visible after filtering.
  SeatSummary summaryFor(List<SeatModel> visibleSeats) {
    var occupied = 0;
    var available = 0;
    var disabled = 0;
    for (final seat in visibleSeats) {
      switch (seat.status) {
        case SeatStatus.occupied:
          occupied++;
          break;
        case SeatStatus.available:
          available++;
          break;
        case SeatStatus.disabled:
          disabled++;
          break;
      }
    }
    return SeatSummary(
      totalSeats: visibleSeats.length,
      activeSeats: occupied + available,
      disabledSeats: disabled,
      occupiedSeats: occupied,
      availableSeats: available,
      activeAllocations: visibleSeats.fold(
        0,
        (total, seat) => total + seat.allocations.length,
      ),
    );
  }

  @override
  List<Object?> get props => [libraryId, summary, seats];
}
