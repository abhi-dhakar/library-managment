import 'package:equatable/equatable.dart';

import 'package:my_library/core/utils/money_format.dart';

/// A student of one library (Phase 2.5).
///
/// Students are **never deleted** — they are deactivated, so the seat
/// allocation history and (Phase 3) the fee ledger survive a departure.
class StudentModel extends Equatable {
  const StudentModel({
    required this.id,
    required this.fullName,
    required this.mobile,
    this.guardianMobile = '',
    this.address = '',
    this.batchId,
    this.monthlyFee,
    this.feeDueDay,
    this.status = 'active',
    this.notes = '',
    this.joinedOn,
    this.deactivatedAt,
    this.deactivationReason = '',
  });

  final String id;
  final String fullName;
  final String mobile;
  final String guardianMobile;
  final String address;

  /// The student's "home" batch. Seats are allocated per batch, so a student
  /// may also hold a seat in another batch.
  final String? batchId;

  final double? monthlyFee;

  /// Day of month (1-28) the fee falls due — the billing-cycle setting.
  final int? feeDueDay;

  final String status;
  final String notes;
  final DateTime? joinedOn;

  /// Set when the student left; cleared again on reactivation.
  final DateTime? deactivatedAt;
  final String deactivationReason;

  bool get isActive => status == 'active';

  String get statusLabel => isActive ? 'Active' : 'Inactive';

  String get feeLabel => MoneyFormat.monthly(monthlyFee);

  String get dueDayLabel =>
      feeDueDay == null ? 'No due day set' : 'Due on the ${feeDueDay}th';

  /// `'Active'` / `'Inactive since 12 Nov 2026'`.
  String get departureLabel {
    if (isActive) return 'Active';
    if (deactivatedAt == null) return 'Inactive';
    return 'Inactive since ${deactivatedAt!.toLocal().toIso8601String().split('T').first}';
  }

  factory StudentModel.fromMap(Map<String, dynamic> map) {
    return StudentModel(
      id: (map['id'] ?? '') as String,
      fullName: (map['full_name'] ?? '') as String,
      mobile: (map['mobile'] ?? '') as String,
      guardianMobile: (map['guardian_mobile'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      batchId: map['batch_id'] as String?,
      monthlyFee: (map['monthly_fee'] as num?)?.toDouble(),
      feeDueDay: (map['fee_due_day'] as num?)?.toInt(),
      status: (map['status'] ?? 'active') as String,
      notes: (map['notes'] ?? '') as String,
      joinedOn: map['joined_on'] == null
          ? null
          : DateTime.tryParse(map['joined_on'] as String),
      deactivatedAt: map['deactivated_at'] == null
          ? null
          : DateTime.tryParse(map['deactivated_at'] as String),
      deactivationReason: (map['deactivation_reason'] ?? '') as String,
    );
  }

  /// Payload for creating the student.
  Map<String, dynamic> toInsertMap(String libraryId) {
    final payload = <String, dynamic>{
      'library_id': libraryId,
      ...toUpdateMap(),
    };
    if (joinedOn == null) {
      payload.remove('joined_on');
    }
    return payload;
  }

  /// Payload for editing the student. The library never changes, and the
  /// status is changed through the activate/deactivate RPCs so the departure
  /// bookkeeping stays consistent.
  Map<String, dynamic> toUpdateMap() {
    return <String, dynamic>{
      'full_name': fullName.trim(),
      'mobile': mobile.trim(),
      'guardian_mobile': guardianMobile.trim(),
      'address': address.trim(),
      'batch_id': batchId,
      'monthly_fee': monthlyFee,
      'fee_due_day': feeDueDay,
      'notes': notes.trim(),
      'joined_on': joinedOn?.toIso8601String().split('T').first,
    };
  }

  StudentModel copyWith({
    String? fullName,
    String? mobile,
    String? guardianMobile,
    String? address,
    String? batchId,
    bool clearBatch = false,
    double? monthlyFee,
    bool clearMonthlyFee = false,
    int? feeDueDay,
    bool clearFeeDueDay = false,
    String? notes,
    DateTime? joinedOn,
    String? status,
  }) {
    return StudentModel(
      id: id,
      fullName: fullName ?? this.fullName,
      mobile: mobile ?? this.mobile,
      guardianMobile: guardianMobile ?? this.guardianMobile,
      address: address ?? this.address,
      batchId: clearBatch ? null : (batchId ?? this.batchId),
      monthlyFee: clearMonthlyFee ? null : (monthlyFee ?? this.monthlyFee),
      feeDueDay: clearFeeDueDay ? null : (feeDueDay ?? this.feeDueDay),
      status: status ?? this.status,
      notes: notes ?? this.notes,
      joinedOn: joinedOn ?? this.joinedOn,
      deactivatedAt: deactivatedAt,
      deactivationReason: deactivationReason,
    );
  }

  @override
  List<Object?> get props => [
    id,
    fullName,
    mobile,
    guardianMobile,
    address,
    batchId,
    monthlyFee,
    feeDueDay,
    status,
    notes,
    joinedOn,
    deactivatedAt,
    deactivationReason,
  ];
}
