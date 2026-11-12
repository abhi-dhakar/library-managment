import 'package:equatable/equatable.dart';

import 'package:my_library/core/utils/time_format.dart';

/// One active "student holds seat in batch" record (Phase 2.3).
///
/// Built from the `seat_matrix` RPC payload, which already joins the student
/// and batch so the matrix screen needs a single round trip.
class SeatAllocationModel extends Equatable {
  const SeatAllocationModel({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.studentMobile,
    required this.batchId,
    required this.batchName,
    this.studentStatus = 'active',
    this.batchStartMinutes,
    this.batchEndMinutes,
    this.startedOn,
    this.allocatedAt,
    this.allocatedByName = '',
  });

  final String id;
  final String studentId;
  final String studentName;
  final String studentMobile;
  final String studentStatus;
  final String batchId;
  final String batchName;
  final int? batchStartMinutes;
  final int? batchEndMinutes;
  final DateTime? startedOn;
  final DateTime? allocatedAt;
  final String allocatedByName;

  /// `'Morning (06:00 AM - 12:00 PM)'`.
  String get batchLabel {
    if (batchStartMinutes == null || batchEndMinutes == null) return batchName;
    return '$batchName (${TimeFormat.formatRange(batchStartMinutes, batchEndMinutes)})';
  }

  bool get isStudentInactive => studentStatus != 'active';

  factory SeatAllocationModel.fromMap(Map<String, dynamic> map) {
    return SeatAllocationModel(
      id: (map['id'] ?? '') as String,
      studentId: (map['student_id'] ?? '') as String,
      studentName: (map['student_name'] ?? '') as String,
      studentMobile: (map['student_mobile'] ?? '') as String,
      studentStatus: (map['student_status'] ?? 'active') as String,
      batchId: (map['batch_id'] ?? '') as String,
      batchName: (map['batch_name'] ?? '') as String,
      batchStartMinutes: TimeFormat.parseMinutes(
        map['batch_start_time'] as String?,
      ),
      batchEndMinutes: TimeFormat.parseMinutes(map['batch_end_time'] as String?),
      startedOn: map['started_on'] == null
          ? null
          : DateTime.tryParse(map['started_on'] as String),
      allocatedAt: map['allocated_at'] == null
          ? null
          : DateTime.tryParse(map['allocated_at'] as String),
      allocatedByName: (map['allocated_by_name'] ?? '') as String,
    );
  }

  @override
  List<Object?> get props => [
    id,
    studentId,
    studentName,
    studentMobile,
    studentStatus,
    batchId,
    batchName,
    batchStartMinutes,
    batchEndMinutes,
    startedOn,
    allocatedAt,
    allocatedByName,
  ];
}
