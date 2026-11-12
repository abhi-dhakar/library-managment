import 'package:equatable/equatable.dart';

import 'package:my_library/core/utils/time_format.dart';

/// Seat counts of one library (Phase 2.6).
///
/// Counted per **physical seat**: a seat with two active allocations in two
/// batches is still one occupied seat.
class SeatCounts extends Equatable {
  const SeatCounts({
    this.total = 0,
    this.active = 0,
    this.disabled = 0,
    this.occupied = 0,
    this.available = 0,
  });

  /// Every configured seat, enabled or not.
  final int total;

  /// Enabled seats (`is_active = true`).
  final int active;

  /// Disabled seats — kept in the total, never used for occupancy.
  final int disabled;

  /// Enabled seats with at least one active allocation.
  final int occupied;

  /// Enabled seats with no active allocation.
  final int available;

  /// `0` when there is nothing to measure.
  double get occupancyRatio => active == 0 ? 0 : occupied / active;

  int get occupancyPercent => (occupancyRatio * 100).round();

  factory SeatCounts.fromMap(Map<String, dynamic> map) {
    return SeatCounts(
      total: (map['total'] as num?)?.toInt() ?? 0,
      active: (map['active'] as num?)?.toInt() ?? 0,
      disabled: (map['disabled'] as num?)?.toInt() ?? 0,
      occupied: (map['occupied'] as num?)?.toInt() ?? 0,
      available: (map['available'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [total, active, disabled, occupied, available];
}

/// Student counts of one library (Phase 2.6).
///
/// Counted as **unique student records**, by `students.status` — not
/// allocations. A student holding seats in two batches is still one student.
class StudentCounts extends Equatable {
  const StudentCounts({this.total = 0, this.active = 0, this.inactive = 0});

  final int total;
  final int active;
  final int inactive;

  factory StudentCounts.fromMap(Map<String, dynamic> map) {
    return StudentCounts(
      total: (map['total'] as num?)?.toInt() ?? 0,
      active: (map['active'] as num?)?.toInt() ?? 0,
      inactive: (map['inactive'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [total, active, inactive];
}

/// Per-batch counts (Phase 2.6 "batch-wise student counts").
///
/// Two numbers are reported because they answer different questions:
///  * [activeAllocations] — student+seat+batch pairs. A student in two batches
///    counts twice, so the batch figures can sum to more than the number of
///    students. This is the number that matters for seat planning.
///  * [assignedStudents] — unique **active students** whose home batch
///    (`students.batch_id`) is this one. This is the billing-style headcount.
class BatchCounts extends Equatable {
  const BatchCounts({
    required this.batchId,
    required this.name,
    required this.activeAllocations,
    required this.assignedStudents,
    this.startMinutes,
    this.endMinutes,
    this.isActive = true,
    this.capacity,
  });

  final String batchId;
  final String name;
  final int? startMinutes;
  final int? endMinutes;
  final bool isActive;
  final int? capacity;

  final int activeAllocations;
  final int assignedStudents;

  String get timeRangeLabel => TimeFormat.formatRange(startMinutes, endMinutes);

  /// `'20 of 40 seats'` / `'No seat limit'`.
  String get capacityLabel => capacity == null
      ? 'No seat limit'
      : '$activeAllocations of $capacity seats';

  factory BatchCounts.fromMap(Map<String, dynamic> map) {
    return BatchCounts(
      batchId: (map['batch_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      startMinutes: TimeFormat.parseMinutes(map['start_time'] as String?),
      endMinutes: TimeFormat.parseMinutes(map['end_time'] as String?),
      isActive: (map['is_active'] as bool?) ?? true,
      capacity: (map['capacity'] as num?)?.toInt(),
      activeAllocations: (map['active_allocations'] as num?)?.toInt() ?? 0,
      assignedStudents: (map['assigned_students'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
    batchId,
    name,
    startMinutes,
    endMinutes,
    isActive,
    capacity,
    activeAllocations,
    assignedStudents,
  ];
}

/// The whole dashboard payload of `library_overview()` (Phase 2.6).
class LibraryOverview extends Equatable {
  const LibraryOverview({
    this.libraryId = '',
    this.seats = const SeatCounts(),
    this.students = const StudentCounts(),
    this.activeAllocations = 0,
    this.batches = const [],
    this.recentStudents = const [],
  });

  final String libraryId;
  final SeatCounts seats;
  final StudentCounts students;

  /// Student+seat+batch pairs currently active. Can exceed the student count.
  final int activeAllocations;

  final List<BatchCounts> batches;

  /// Last five students added, newest first — a small "recent activity" block.
  final List<RecentStudent> recentStudents;

  static const LibraryOverview empty = LibraryOverview();

  factory LibraryOverview.fromMap(Map<String, dynamic> map) {
    final seats = map['seats'];
    final students = map['students'];
    final batches = map['batches'];
    final recent = map['recent_students'];

    return LibraryOverview(
      libraryId: (map['library_id'] ?? '') as String,
      seats: seats is Map
          ? SeatCounts.fromMap(Map<String, dynamic>.from(seats))
          : const SeatCounts(),
      students: students is Map
          ? StudentCounts.fromMap(Map<String, dynamic>.from(students))
          : const StudentCounts(),
      activeAllocations: (map['active_allocations'] as num?)?.toInt() ?? 0,
      batches: batches is List
          ? batches
                .map(
                  (item) =>
                      BatchCounts.fromMap(Map<String, dynamic>.from(item as Map)),
                )
                .toList()
          : const [],
      recentStudents: recent is List
          ? recent
                .map(
                  (item) => RecentStudent.fromMap(
                    Map<String, dynamic>.from(item as Map),
                  ),
                )
                .toList()
          : const [],
    );
  }

  @override
  List<Object?> get props => [
    libraryId,
    seats,
    students,
    activeAllocations,
    batches,
    recentStudents,
  ];
}

/// One line of the "recent students" block.
class RecentStudent extends Equatable {
  const RecentStudent({
    required this.id,
    required this.fullName,
    required this.mobile,
    this.status = 'active',
    this.joinedOn,
  });

  final String id;
  final String fullName;
  final String mobile;
  final String status;
  final DateTime? joinedOn;

  bool get isActive => status == 'active';

  factory RecentStudent.fromMap(Map<String, dynamic> map) {
    return RecentStudent(
      id: (map['id'] ?? '') as String,
      fullName: (map['full_name'] ?? '') as String,
      mobile: (map['mobile'] ?? '') as String,
      status: (map['status'] ?? 'active') as String,
      joinedOn: map['joined_on'] == null
          ? null
          : DateTime.tryParse(map['joined_on'] as String),
    );
  }

  @override
  List<Object?> get props => [id, fullName, mobile, status, joinedOn];
}
