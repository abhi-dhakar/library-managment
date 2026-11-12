import 'package:equatable/equatable.dart';

import 'package:my_library/core/utils/time_format.dart';

/// The operational profile of one library (Phase 2.1).
///
/// Money is exposed as a `double` for display only; the database stores it as
/// `numeric(12,2)` so the ledger never uses floating point (Phase 3).
class LibraryProfile extends Equatable {
  const LibraryProfile({
    required this.id,
    required this.name,
    this.address = '',
    this.contactMobile = '',
    this.openingMinutes,
    this.closingMinutes,
    this.totalSeatCapacity,
    this.defaultMonthlyFee,
    this.defaultFeeDueDay,
    this.createdAt,
  });

  final String id;
  final String name;
  final String address;

  /// Public contact number of the library. Profile data, not an auth factor.
  final String contactMobile;

  /// Daily opening time as minutes since midnight (null = not configured).
  final int? openingMinutes;

  /// Daily closing time as minutes since midnight (null = not configured).
  final int? closingMinutes;

  /// Configured maximum number of seats; null means unlimited.
  final int? totalSeatCapacity;

  final double? defaultMonthlyFee;

  /// Day of month (1-28) a student fee falls due by default.
  final int? defaultFeeDueDay;

  final DateTime? createdAt;

  /// Operating hours as a readable label, e.g. `06:00 AM - 10:00 PM`.
  String get hoursLabel {
    if (openingMinutes == null && closingMinutes == null) return 'Not set';
    return TimeFormat.formatRange(openingMinutes, closingMinutes);
  }

  /// Capacity label, e.g. `40 seats` or `Not set`.
  String get capacityLabel =>
      totalSeatCapacity == null ? 'Not set' : '$totalSeatCapacity seats';

  bool get hasOperatingHours =>
      openingMinutes != null && closingMinutes != null;

  factory LibraryProfile.fromMap(Map<String, dynamic> map) {
    return LibraryProfile(
      id: (map['id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      contactMobile: (map['contact_mobile'] ?? '') as String,
      openingMinutes: TimeFormat.parseMinutes(map['opening_time'] as String?),
      closingMinutes: TimeFormat.parseMinutes(map['closing_time'] as String?),
      totalSeatCapacity: (map['total_seat_capacity'] as num?)?.toInt(),
      defaultMonthlyFee: (map['default_monthly_fee'] as num?)?.toDouble(),
      defaultFeeDueDay: (map['default_fee_due_day'] as num?)?.toInt(),
      createdAt: map['created_at'] == null
          ? null
          : DateTime.tryParse(map['created_at'] as String),
    );
  }

  /// The PATCH payload sent to the `libraries` table.
  ///
  /// Nulls are sent explicitly so an owner can clear a value again.
  Map<String, dynamic> toUpdateMap() {
    return <String, dynamic>{
      'name': name.trim(),
      'address': address.trim(),
      'contact_mobile': contactMobile.trim(),
      'opening_time': openingMinutes == null
          ? null
          : TimeFormat.toPostgresTime(openingMinutes!),
      'closing_time': closingMinutes == null
          ? null
          : TimeFormat.toPostgresTime(closingMinutes!),
      'total_seat_capacity': totalSeatCapacity,
      'default_monthly_fee': defaultMonthlyFee,
      'default_fee_due_day': defaultFeeDueDay,
    };
  }

  LibraryProfile copyWith({
    String? name,
    String? address,
    String? contactMobile,
    int? openingMinutes,
    bool clearOpening = false,
    int? closingMinutes,
    bool clearClosing = false,
    int? totalSeatCapacity,
    bool clearCapacity = false,
    double? defaultMonthlyFee,
    bool clearMonthlyFee = false,
    int? defaultFeeDueDay,
    bool clearDueDay = false,
  }) {
    return LibraryProfile(
      id: id,
      name: name ?? this.name,
      address: address ?? this.address,
      contactMobile: contactMobile ?? this.contactMobile,
      openingMinutes: clearOpening ? null : (openingMinutes ?? this.openingMinutes),
      closingMinutes: clearClosing ? null : (closingMinutes ?? this.closingMinutes),
      totalSeatCapacity: clearCapacity
          ? null
          : (totalSeatCapacity ?? this.totalSeatCapacity),
      defaultMonthlyFee: clearMonthlyFee
          ? null
          : (defaultMonthlyFee ?? this.defaultMonthlyFee),
      defaultFeeDueDay: clearDueDay
          ? null
          : (defaultFeeDueDay ?? this.defaultFeeDueDay),
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    address,
    contactMobile,
    openingMinutes,
    closingMinutes,
    totalSeatCapacity,
    defaultMonthlyFee,
    defaultFeeDueDay,
    createdAt,
  ];
}
