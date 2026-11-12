import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/seats/data/seat_datasource.dart';
import 'package:my_library/features/seats/domain/seat_generation_result.dart';
import 'package:my_library/features/seats/domain/seat_matrix.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';

/// Business rules for seats and allocations (Phase 2.3 / 2.4).
///
/// Every rule enforced here is also enforced by the backend (RLS, triggers and
/// the allocation RPCs). The client checks exist so the owner gets an immediate
/// message; they are never the only line of defence.
class SeatRepository {
  SeatRepository(this._datasource);

  final SeatDatasource _datasource;

  static const int maxBulkSeats = 500;

  Future<SeatMatrix> fetchMatrix(String libraryId) async {
    if (libraryId.isEmpty) {
      throw const ServerFailure('No library selected.');
    }
    return _datasource.fetchMatrix(libraryId);
  }

  Future<void> createSeat({
    required String libraryId,
    required String label,
    String? batchId,
  }) {
    if (label.trim().isEmpty) {
      throw const ValidationFailure('Seat number/name is required.');
    }
    return _datasource.createSeat(
      libraryId: libraryId,
      label: label,
      batchId: batchId,
    );
  }

  Future<void> updateSeat({
    required String seatId,
    required String label,
    required bool isActive,
    String? batchId,
  }) {
    if (label.trim().isEmpty) {
      throw const ValidationFailure('Seat number/name is required.');
    }
    return _datasource.updateSeat(
      seatId: seatId,
      label: label,
      isActive: isActive,
      batchId: batchId,
    );
  }

  Future<SeatGenerationResult> generateSeats({
    required String libraryId,
    required int count,
    required String prefix,
    required int startNumber,
    required int padding,
    String? batchId,
  }) {
    if (count < 1 || count > maxBulkSeats) {
      throw const ValidationFailure(
        'Enter a number of seats between 1 and $maxBulkSeats.',
      );
    }
    if (startNumber < 0) {
      throw const ValidationFailure('The starting number cannot be negative.');
    }
    if (padding < 0 || padding > 6) {
      throw const ValidationFailure('Digit padding must be between 0 and 6.');
    }
    return _datasource.generateSeats(
      libraryId: libraryId,
      count: count,
      prefix: prefix,
      startNumber: startNumber,
      padding: padding,
      batchId: batchId,
    );
  }

  /// Allocates [seat] to [student] in [batch].
  ///
  /// `student` and `batch` are validated locally only for a fast message; the
  /// `allocate_seat` RPC repeats every check inside one transaction.
  Future<void> allocate({
    required String libraryId,
    required SeatModel seat,
    required String studentId,
    required String batchId,
    required DateTime startedOn,
  }) {
    if (!seat.isActive) {
      throw ValidationFailure(
        'Seat ${seat.label} is disabled. Enable it before allocating.',
      );
    }
    if (!seat.allowsBatch(batchId)) {
      throw ValidationFailure(
        'Seat ${seat.label} is reserved for ${seat.batchName ?? 'another batch'}.',
      );
    }
    if (studentId.isEmpty) {
      throw const ValidationFailure('Choose a student first.');
    }
    if (batchId.isEmpty) {
      throw const ValidationFailure('Choose a batch first.');
    }
    final existing = seat.allocationFor(batchId);
    if (existing != null) {
      throw ValidationFailure(
        'Seat ${seat.label} is already allocated to ${existing.studentName} '
        'in this batch.',
      );
    }
    return _datasource.allocate(
      libraryId: libraryId,
      seatId: seat.id,
      studentId: studentId,
      batchId: batchId,
      startedOn: _formatDate(startedOn),
    );
  }

  Future<void> release({
    required String allocationId,
    required String reason,
  }) {
    return _datasource.release(allocationId: allocationId, reason: reason);
  }

  Future<void> transfer({
    required String allocationId,
    required String newSeatId,
  }) {
    if (newSeatId.isEmpty) {
      throw const ValidationFailure('Choose the new seat first.');
    }
    return _datasource.transfer(
      allocationId: allocationId,
      newSeatId: newSeatId,
    );
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}
