import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_dropdown.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/seats/domain/seat_model.dart';
import 'package:my_library/features/seats/domain/seat_providers.dart';

/// Create one seat, or edit its label / batch restriction / enabled state
/// (Phase 2.3).
class SeatFormSheet extends ConsumerStatefulWidget {
  const SeatFormSheet({super.key, this.seat, this.initialBatchId});

  /// The seat to edit, or null to create a new one.
  final SeatModel? seat;

  /// Batch preselected when creating a seat from a filtered view.
  final String? initialBatchId;

  static Future<bool> show(
    BuildContext context, {
    SeatModel? seat,
    String? initialBatchId,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SeatFormSheet(
        seat: seat,
        initialBatchId: initialBatchId,
      ),
    );
    return saved ?? false;
  }

  @override
  ConsumerState<SeatFormSheet> createState() => _SeatFormSheetState();
}

class _SeatFormSheetState extends ConsumerState<SeatFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late String? _batchId;
  late bool _isActive;

  bool get _isEditing => widget.seat != null;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.seat?.label ?? '');
    _batchId = widget.seat?.batchId ?? widget.initialBatchId;
    _isActive = widget.seat?.isActive ?? true;
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final notifier = ref.read(seatMatrixProvider.notifier);
    final saved = _isEditing
        ? await notifier.updateSeat(
            seat: widget.seat!,
            label: _labelController.text,
            isActive: _isActive,
            batchId: _batchId,
          )
        : await notifier.createSeat(
            label: _labelController.text,
            batchId: _batchId,
          );
    if (!mounted) return;

    if (saved) {
      AppSnackBar.show(
        context,
        _isEditing
            ? 'Seat ${_labelController.text.trim()} updated.'
            : 'Seat ${_labelController.text.trim()} added.',
      );
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(seatMatrixProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not save the seat.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(
      seatMatrixProvider.select((state) => state.isSaving),
    );
    final batches = ref.watch(batchesProvider).items;

    return AppBottomSheet(
      title: _isEditing ? 'Edit seat' : 'New seat',
      subtitle:
          'A seat with no batch can be used by every batch — one student per '
          'batch at a time.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Seat number / name',
                hint: 'A-12',
                controller: _labelController,
                validator: (value) =>
                    Validators.required(value, field: 'Seat number'),
              ),
              const SizedBox(height: 16),
              AppDropdown<String?>(
                label: 'Batch restriction',
                icon: Icons.schedule_rounded,
                value: _batchId,
                hint: 'Any batch',
                items: <DropdownMenuItem<String?>>[
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Any batch'),
                  ),
                  ...batches.map(
                    (BatchModel batch) => DropdownMenuItem<String?>(
                      value: batch.id,
                      child: Text(
                        '${batch.name} (${batch.timeRangeLabel})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _batchId = value),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                  title: const Text('Enabled'),
                  subtitle: const Text(
                    'A disabled seat keeps its history and cannot be allocated.',
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
              const SizedBox(height: 16),
              AppButton(
                isLoading: isSaving,
                onPressed: _submit,
                child: Text(_isEditing ? 'Save seat' : 'Add seat'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
