import 'package:equatable/equatable.dart';

import 'package:my_library/core/utils/time_format.dart';

/// A configurable daily time slot of a library (Phase 2.2).
///
/// Batches are never hardcoded: an owner creates as many as they need. Seats
/// are shared between batches, and active batches may not overlap in time, so
/// one seat can serve one student per batch without double-booking.
class BatchModel extends Equatable {
  const BatchModel({
    required this.id,
    required this.libraryId,
    required this.name,
    required this.startMinutes,
    required this.endMinutes,
    this.isActive = true,
    this.capacity,
    this.sortOrder = 0,
  });

  final String id;
  final String libraryId;
  final String name;

  /// Start of the slot, in minutes since midnight.
  final int startMinutes;

  /// End of the slot, in minutes since midnight (always later than the start).
  final int endMinutes;

  final bool isActive;

  /// Optional maximum number of active students in the batch.
  final int? capacity;

  final int sortOrder;

  /// `'06:00 AM - 12:00 PM'`.
  String get timeRangeLabel => TimeFormat.formatRange(startMinutes, endMinutes);

  /// `'6h'`.
  String get durationLabel => TimeFormat.formatDuration(endMinutes - startMinutes);

  /// `'20 of 40 seats'` or `'No seat limit'`.
  String get capacityLabel =>
      capacity == null ? 'No seat limit' : 'Limited to $capacity seats';

  /// True when the two batches would share any minute of the day.
  bool overlaps(BatchModel other) =>
      startMinutes < other.endMinutes && other.startMinutes < endMinutes;

  factory BatchModel.fromMap(Map<String, dynamic> map) {
    return BatchModel(
      id: (map['id'] ?? '') as String,
      libraryId: (map['library_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      startMinutes: TimeFormat.parseMinutes(map['start_time'] as String?) ?? 0,
      endMinutes: TimeFormat.parseMinutes(map['end_time'] as String?) ?? 0,
      isActive: (map['is_active'] as bool?) ?? true,
      capacity: (map['capacity'] as num?)?.toInt(),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  /// Payload for creating the batch.
  Map<String, dynamic> toInsertMap() {
    return <String, dynamic>{
      'library_id': libraryId,
      'name': name.trim(),
      'start_time': TimeFormat.toPostgresTime(startMinutes),
      'end_time': TimeFormat.toPostgresTime(endMinutes),
      'is_active': isActive,
      'capacity': capacity,
      'sort_order': sortOrder,
    };
  }

  /// Payload for editing the batch (the library never moves).
  Map<String, dynamic> toUpdateMap() {
    return <String, dynamic>{
      'name': name.trim(),
      'start_time': TimeFormat.toPostgresTime(startMinutes),
      'end_time': TimeFormat.toPostgresTime(endMinutes),
      'is_active': isActive,
      'capacity': capacity,
      'sort_order': sortOrder,
    };
  }

  BatchModel copyWith({
    String? name,
    int? startMinutes,
    int? endMinutes,
    bool? isActive,
    int? capacity,
    bool clearCapacity = false,
    int? sortOrder,
  }) {
    return BatchModel(
      id: id,
      libraryId: libraryId,
      name: name ?? this.name,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      isActive: isActive ?? this.isActive,
      capacity: clearCapacity ? null : (capacity ?? this.capacity),
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  List<Object?> get props => [
    id,
    libraryId,
    name,
    startMinutes,
    endMinutes,
    isActive,
    capacity,
    sortOrder,
  ];
}
