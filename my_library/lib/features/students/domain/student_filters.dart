import 'package:my_library/features/students/domain/student_allocation.dart';
import 'package:my_library/features/students/domain/student_model.dart';

/// Pure filtering rules for the student list (Phase 2.5).
///
/// Kept out of the widgets so they can be unit tested:
///   * `query` matches the name (case-insensitive) or the mobile number;
///   * `batchId` matches a student assigned to that batch **or** currently
///     holding a seat in it, because the two can differ;
///   * `seatId` matches students with an **active** allocation on that seat;
///   * `status` is `'active'` or `'inactive'`.
List<StudentModel> filterStudents({
  required List<StudentModel> students,
  required Map<String, List<StudentAllocation>> allocationsByStudent,
  String query = '',
  String? batchId,
  String? seatId,
  String? status,
}) {
  final needle = query.trim().toLowerCase();
  final digits = needle.replaceAll(RegExp(r'[^0-9]'), '');

  return students.where((student) {
    if (needle.isNotEmpty) {
      final nameMatches = student.fullName.toLowerCase().contains(needle);
      final mobileMatches =
          digits.isNotEmpty &&
          student.mobile.replaceAll(RegExp(r'[^0-9]'), '').contains(digits);
      if (!nameMatches && !mobileMatches) return false;
    }

    if (status == 'active' && !student.isActive) return false;
    if (status == 'inactive' && student.isActive) return false;

    final allocations = activeAllocationsFor(allocationsByStudent, student.id);

    if (batchId != null) {
      final inBatch =
          student.batchId == batchId ||
          allocations.any((allocation) => allocation.batchId == batchId);
      if (!inBatch) return false;
    }

    if (seatId != null) {
      if (!allocations.any((allocation) => allocation.seatId == seatId)) {
        return false;
      }
    }

    return true;
  }).toList();
}

/// Active (unreleased) allocations of one student.
List<StudentAllocation> activeAllocationsFor(
  Map<String, List<StudentAllocation>> allocationsByStudent,
  String studentId,
) {
  final all = allocationsByStudent[studentId];
  if (all == null) return const [];
  return all.where((allocation) => allocation.isActive).toList();
}

/// Released allocations of one student, newest first — the seat history shown
/// on the student profile.
List<StudentAllocation> allocationHistoryFor(
  Map<String, List<StudentAllocation>> allocationsByStudent,
  String studentId,
) {
  final all = allocationsByStudent[studentId];
  if (all == null) return const [];
  final released = all.where((allocation) => !allocation.isActive).toList();
  released.sort((a, b) {
    final left = a.releasedAt;
    final right = b.releasedAt;
    if (left == null || right == null) return 0;
    return right.compareTo(left);
  });
  return released;
}

/// A seat that currently has at least one active allocation, for the seat
/// filter dropdown.
class SeatOption {
  const SeatOption({required this.id, required this.label});

  final String id;
  final String label;
}

List<SeatOption> occupiedSeatOptions(
  Map<String, List<StudentAllocation>> allocationsByStudent,
) {
  final options = <String, SeatOption>{};
  for (final allocations in allocationsByStudent.values) {
    for (final allocation in allocations) {
      if (!allocation.isActive) continue;
      options[allocation.seatId] = SeatOption(
        id: allocation.seatId,
        label: allocation.seatLabel,
      );
    }
  }
  final sorted = options.values.toList();
  sorted.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  return sorted;
}

/// `'A-12, B-3'` — the seats a student currently holds.
String seatSummary(
  Map<String, List<StudentAllocation>> allocationsByStudent,
  String studentId,
) {
  final active = activeAllocationsFor(allocationsByStudent, studentId);
  if (active.isEmpty) return 'No seat';
  return active.map((allocation) => allocation.seatLabel).join(', ');
}
