import 'package:equatable/equatable.dart';

/// A student of one library.
///
/// Phase 2.3/2.4 only need enough of a student to allocate a seat; the full
/// student management screens (search, filters, deactivate, fee fields) are
/// Phase 2.5. Students are never deleted — they are deactivated, so allocation
/// and (Phase 3) fee history survive.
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
    this.joinedOn,
  });

  final String id;
  final String fullName;
  final String mobile;
  final String guardianMobile;
  final String address;
  final String? batchId;
  final double? monthlyFee;
  final int? feeDueDay;
  final String status;
  final DateTime? joinedOn;

  bool get isActive => status == 'active';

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
      joinedOn: map['joined_on'] == null
          ? null
          : DateTime.tryParse(map['joined_on'] as String),
    );
  }

  /// Payload for creating the student.
  Map<String, dynamic> toInsertMap(String libraryId) {
    return <String, dynamic>{
      'library_id': libraryId,
      'full_name': fullName.trim(),
      'mobile': mobile.trim(),
      'guardian_mobile': guardianMobile.trim(),
      'address': address.trim(),
      'batch_id': batchId,
      'monthly_fee': monthlyFee,
      'fee_due_day': feeDueDay,
    };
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
    joinedOn,
  ];
}
