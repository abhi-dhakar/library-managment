import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_dropdown.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/library_profile/domain/library_profile_provider.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/presentation/student_picker.dart';

/// Allocate a seat to a student for one batch (Phase 2.3).
///
/// The backend repeats every check (seat/student/batch ownership, double
/// booking, disabled seat, batch capacity) inside a transaction, so a stale
/// screen cannot create an invalid allocation.
class SeatAllocationSheet extends ConsumerStatefulWidget {
  const SeatAllocationSheet({super.key, required this.seat});

  final SeatModel seat;

  static Future<bool> show(BuildContext context, SeatModel seat) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SeatAllocationSheet(seat: seat),
    );
    return done ?? false;
  }

  @override
  ConsumerState<SeatAllocationSheet> createState() =>
      _SeatAllocationSheetState();
}

class _SeatAllocationSheetState extends ConsumerState<SeatAllocationSheet> {
  String? _batchId;
  StudentModel? _student;
  DateTime _startedOn = DateTime.now();

  @override
  void initState() {
    super.initState();
    _batchId = widget.seat.batchId;
    if (_batchId == null) {
      final batches = ref.read(activeBatchesProvider);
      if (batches.isNotEmpty) _batchId = batches.first.id;
    }
  }

  List<BatchModel> _allowedBatches(List<BatchModel> batches) {
    return batches.where((batch) => widget.seat.allowsBatch(batch.id)).toList();
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startedOn,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (picked != null) setState(() => _startedOn = picked);
  }

  Future<void> _submit() async {
    final batchId = _batchId;
    final student = _student;

    if (batchId == null) {
      AppSnackBar.showError(context, 'Choose a batch.');
      return;
    }
    if (student == null) {
      AppSnackBar.showError(context, 'Choose a student.');
      return;
    }

    final done = await ref
        .read(seatMatrixProvider.notifier)
        .allocate(
          seat: widget.seat,
          studentId: student.id,
          batchId: batchId,
          startedOn: _startedOn,
        );
    if (!mounted) return;

    if (done) {
      AppSnackBar.show(
        context,
        'Seat ${widget.seat.label} allocated to ${student.fullName}.',
      );
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(seatMatrixProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not allocate the seat.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      seatMatrixProvider.select((state) => state.isSaving),
    );
    final batches = _allowedBatches(ref.watch(activeBatchesProvider));
    final profile = ref.watch(libraryProfileProvider).profile;

    return AppBottomSheet(
      title: 'Allocate seat ${widget.seat.label}',
      subtitle:
          'One student per seat per batch. The same seat can still be used by '
          'another batch.',
      children: [
        if (batches.isEmpty)
          Text(
            'No active batch can use this seat yet. Create an active batch '
            'first.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          )
        else ...[
          AppDropdown<String>(
            label: 'Batch',
            icon: Icons.schedule_rounded,
            value: _batchId,
            hint: 'Choose a batch',
            items: batches
                .map(
                  (batch) => DropdownMenuItem<String>(
                    value: batch.id,
                    child: Text(
                      '${batch.name} (${batch.timeRangeLabel})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _batchId = value),
          ),
          const SizedBox(height: 16),
        ],
        StudentPicker(
          selected: _student,
          batchId: _batchId,
          defaultMonthlyFee: profile?.defaultMonthlyFee,
          defaultDueDay: profile?.defaultFeeDueDay,
          onSelected: (student) => setState(() => _student = student),
        ),
        const SizedBox(height: 16),
        InkWell(
          onTap: _pickStartDate,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.calendar_today_rounded),
            ),
            child: Text(
              'From ${DateFormat.yMMMd().format(_startedOn)}',
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          isLoading: isSaving,
          onPressed: _submit,
          child: const Text('Allocate seat'),
        ),
      ],
    );
  }
}
