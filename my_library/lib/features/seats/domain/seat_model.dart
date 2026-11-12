import 'package:equatable/equatable.dart';

import 'package:my_library/features/seats/domain/seat_allocation_model.dart';

/// The state a seat is in right now.
///
/// States are **derived** from the seat and its active allocations — never
/// stored — so the matrix can never disagree with the allocation history.
/// "Reserved" (project.md 2.3) is not enabled in Phase 2.
enum SeatStatus {
  /// Active seat with no active allocation.
  available,

  /// Active seat with at least one active allocation.
  occupied,

  /// Turned off by the owner: kept for history, never allocatable.
  disabled,
}

/// One physical seat and its current allocations (Phase 2.3 / 2.4).
class SeatModel extends Equatable {
  const SeatModel({
    required this.id,
    required this.label,
    required this.isActive,
    this.sortOrder = 0,
    this.notes = '',
    this.batchId,
    this.batchName,
    this.allocations = const [],
  });

  final String id;

  /// Seat number/name shown in the matrix, e.g. `A-12`.
  final String label;

  final int sortOrder;

  /// `false` = Disabled.
  final bool isActive;

  final String notes;

  /// Optional batch restriction; null means every batch may use this seat.
  final String? batchId;

  final String? batchName;

  /// Currently active allocations, one per batch at most.
  final List<SeatAllocationModel> allocations;

  SeatStatus get status {
    if (!isActive) return SeatStatus.disabled;
    return allocations.isEmpty ? SeatStatus.available : SeatStatus.occupied;
  }

  bool get isFree => status == SeatStatus.available;

  /// True when this seat may be allocated to [targetBatchId].
  bool allowsBatch(String? targetBatchId) {
    if (!isActive) return false;
    if (batchId == null) return true;
    return targetBatchId == null || batchId == targetBatchId;
  }

  /// The active allocation for one batch, if any.
  SeatAllocationModel? allocationFor(String batchId) {
    for (final allocation in allocations) {
      if (allocation.batchId == batchId) return allocation;
    }
    return null;
  }

  /// Filtering helper: does this seat match the selected status filter?
  bool matchesStatus(SeatStatus? filter) =>
      filter == null || filter == status;

  /// Filtering helper: does this seat match the selected batch filter?
  ///
  /// A seat restricted to another batch is hidden; a seat with no restriction
  /// always matches.
  bool matchesBatch(String? filterBatchId) =>
      filterBatchId == null || batchId == null || batchId == filterBatchId;

  /// Filtering helper for the seat list search box.
  bool matchesSearch(String query) {
    if (query.trim().isEmpty) return true;
    final needle = query.trim().toLowerCase();
    if (label.toLowerCase().contains(needle)) return true;
    return allocations.any(
      (allocation) =>
          allocation.studentName.toLowerCase().contains(needle) ||
          allocation.studentMobile.contains(needle),
    );
  }

  /// Names of the students currently holding this seat, for list rows.
  String get occupantSummary {
    if (allocations.isEmpty) return '';
    return allocations.map((allocation) => allocation.studentName).join(', ');
  }

  factory SeatModel.fromMap(Map<String, dynamic> map) {
    final rawAllocations = map['allocations'];
    return SeatModel(
      id: (map['id'] ?? '') as String,
      label: (map['label'] ?? '') as String,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isActive: (map['is_active'] as bool?) ?? true,
      notes: (map['notes'] ?? '') as String,
      batchId: map['batch_id'] as String?,
      batchName: map['batch_name'] as String?,
      allocations: rawAllocations is List
          ? rawAllocations
                .whereType<Map>()
                .map(
                  (allocation) => SeatAllocationModel.fromMap(
                    Map<String, dynamic>.from(allocation),
                  ),
                )
                .toList()
          : const [],
    );
  }

  @override
  List<Object?> get props => [
    id,
    label,
    sortOrder,
    isActive,
    notes,
    batchId,
    batchName,
    allocations,
  ];
}
