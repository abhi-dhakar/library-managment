import 'package:equatable/equatable.dart';

/// Domain model combining the auth user, profile, and library membership.
///
/// This is the single source of truth for "who is signed in and what can they
/// do". It is constructed from Supabase query results in the repository.
class UserModel extends Equatable {
  const UserModel({
    required this.id,
    required this.fullName,
    required this.mobile,
    required this.libraryId,
    required this.libraryName,
    required this.role,
    required this.approvalStatus,
  });

  /// Supabase Auth user ID.
  final String id;

  /// Owner's full name from `profiles.full_name`.
  final String fullName;

  /// Verified mobile number.
  final String mobile;

  /// ID of the library the owner is a member of.
  final String libraryId;

  /// Name of the library.
  final String libraryName;

  /// Membership role (e.g. 'owner').
  final String role;

  /// Approval status: pending | approved | rejected | suspended.
  final String approvalStatus;

  /// Whether the owner may access protected library data.
  bool get isApproved => approvalStatus == 'approved';

  /// Whether registration is awaiting review.
  bool get isPending => approvalStatus == 'pending';

  /// Whether registration was rejected.
  bool get isRejected => approvalStatus == 'rejected';

  /// Whether access has been disabled.
  bool get isSuspended => approvalStatus == 'suspended';

  /// Creates a [UserModel] from a Supabase row map.
  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as String,
      fullName: (map['full_name'] ?? '') as String,
      mobile: (map['mobile'] ?? '') as String,
      libraryId: (map['library_id'] ?? '') as String,
      libraryName: (map['library_name'] ?? '') as String,
      role: (map['role'] ?? '') as String,
      approvalStatus: (map['approval_status'] ?? 'pending') as String,
    );
  }

  @override
  List<Object?> get props => [
        id,
        fullName,
        mobile,
        libraryId,
        libraryName,
        role,
        approvalStatus,
      ];
}
