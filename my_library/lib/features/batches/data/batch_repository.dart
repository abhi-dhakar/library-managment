import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/features/batches/data/batch_datasource.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';

/// Business rules for batches (Phase 2.2).
///
/// The time-slot overlap check is done here so the owner gets an immediate,
/// readable message; the database trigger repeats it so the rule holds even if
/// a client skips the check.
class BatchRepository {
  BatchRepository(this._datasource);

  final BatchDatasource _datasource;

  Future<List<BatchModel>> fetchAll(String libraryId) async {
    if (libraryId.isEmpty) {
      throw const ServerFailure('No library selected.');
    }
    return _datasource.fetchAll(libraryId);
  }

  Future<void> create(BatchModel batch, {required List<BatchModel> existing}) async {
    _validate(batch);
    _rejectOverlap(batch, existing, ignoreId: null);
    return _datasource.create(batch);
  }

  Future<void> update(BatchModel batch, {required List<BatchModel> existing}) async {
    _validate(batch);
    _rejectOverlap(batch, existing, ignoreId: batch.id);
    return _datasource.update(batch);
  }

  Future<void> delete(String batchId) => _datasource.delete(batchId);

  void _validate(BatchModel batch) {
    if (batch.name.trim().isEmpty) {
      throw const ValidationFailure('Batch name is required.');
    }
    if (batch.endMinutes <= batch.startMinutes) {
      throw const ValidationFailure(
        'The end time must be later than the start time.',
      );
    }
    if (batch.capacity != null && batch.capacity! < 1) {
      throw const ValidationFailure('Capacity must be at least 1 seat.');
    }
  }

  void _rejectOverlap(
    BatchModel batch,
    List<BatchModel> existing, {
    required String? ignoreId,
  }) {
    if (!batch.isActive) return;
    for (final other in existing) {
      if (other.id == ignoreId || !other.isActive) continue;
      if (batch.overlaps(other)) {
        throw ValidationFailure(
          'This overlaps "${other.name}" (${other.timeRangeLabel}). '
          'Seats are shared between batches, so active batches may not '
          'overlap.',
        );
      }
    }
  }
}
