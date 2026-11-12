import 'package:equatable/equatable.dart';

/// Outcome of a bulk seat generation call (`generate_seats` RPC).
class SeatGenerationResult extends Equatable {
  const SeatGenerationResult({
    this.created = 0,
    this.skipped = 0,
    this.totalSeats = 0,
  });

  final int created;

  /// Labels that already existed and were therefore not created again.
  final int skipped;

  final int totalSeats;

  /// Human summary shown in the snackbar after generating.
  String get summary {
    if (created == 0 && skipped > 0) {
      return 'No new seats: $skipped of those labels already exist.';
    }
    if (skipped == 0) {
      return 'Created $created seat${created == 1 ? '' : 's'}.';
    }
    return 'Created $created seat${created == 1 ? '' : 's'} '
        '($skipped existing labels skipped).';
  }

  factory SeatGenerationResult.fromMap(Map<String, dynamic> map) {
    return SeatGenerationResult(
      created: (map['created'] as num?)?.toInt() ?? 0,
      skipped: (map['skipped'] as num?)?.toInt() ?? 0,
      totalSeats: (map['total_seats'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [created, skipped, totalSeats];
}
