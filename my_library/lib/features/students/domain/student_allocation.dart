import 'package:equatable/equatable.dart';

import 'package:my_library/core/utils/time_format.dart';

/// One seat allocation as seen from a student (Phase 2.5).
///
/// Built from a `seat_allocations` query with the seat and batch embedded, so
/// the student list can show "A-12 · Morning" without another round trip.
class StudentAllocation extends Equatable {
  const StudentAllocation({
    required this.id,
    required this.studentId,
    required this.seatId,
    required this.seatLabel,
    required this.batchId,
    required this.batchName,
    this.batchStartMinutes,
    this.batchEndMinutes,
    this.startedOn,
    this.releasedAt,
    this.releaseReason = '',
  });

  final String id;
  final String studentId;
  final String seatId;
  final String seatLabel;
  final String batchId;
  final String batchName;
  final int? batchStartMinutes;
  final int? batchEndMinutes;
  final DateTime? startedOn;

  /// Null while the allocation is active.
  final DateTime? releasedAt;
  final String releaseReason;

  bool get isActive => releasedAt == null;

  /// `'A-12 · Morning (06:00 AM - 12:00 PM)'`.
  String get label {
    final window = batchStartMinutes == null || batchEndMinutes == null
        ? batchName
        : '$batchName (${TimeFormat.formatRange(batchStartMinutes, batchEndMinutes)})';
    return '$seatLabel · $window';
  }

  factory StudentAllocation.fromMap(Map<String, dynamic> map) {
    final seat = map['seats'];
    final batch = map['batches'];
    final seatMap = seat is Map ? Map<String, dynamic>.from(seat) : null;
    final batchMap = batch is Map ? Map<String, dynamic>.from(batch) : null;

    return StudentAllocation(
      id: (map['id'] ?? '') as String,
      studentId: (map['student_id'] ?? '') as String,
      seatId: (map['seat_id'] ?? '') as String,
      seatLabel: (seatMap?['label'] ?? '') as String,
      batchId: (map['batch_id'] ?? '') as String,
      batchName: (batchMap?['name'] ?? '') as String,
      batchStartMinutes: TimeFormat.parseMinutes(
        batchMap?['start_time'] as String?,
      ),
      batchEndMinutes: TimeFormat.parseMinutes(batchMap?['end_time'] as String?),
      startedOn: map['started_on'] == null
          ? null
          : DateTime.tryParse(map['started_on'] as String),
      releasedAt: map['released_at'] == null
          ? null
          : DateTime.tryParse(map['released_at'] as String),
      releaseReason: (map['release_reason'] ?? '') as String,
    );
  }

  @override
  List<Object?> get props => [
    id,
    studentId,
    seatId,
    seatLabel,
    batchId,
    batchName,
    batchStartMinutes,
    batchEndMinutes,
    startedOn,
    releasedAt,
    releaseReason,
  ];
}
