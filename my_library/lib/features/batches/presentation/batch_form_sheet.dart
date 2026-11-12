import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/core/widgets/app_time_field.dart';
import 'package:my_library/features/auth/domain/library_provider.dart';
import 'package:my_library/features/batches/domain/batch_model.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';

/// Create or edit one batch (Phase 2.2).
///
/// Batches are fully configurable — name, start, end, optional seat limit and
/// an active switch. Nothing about "morning" or "evening" is hardcoded.
class BatchFormSheet extends ConsumerStatefulWidget {
  const BatchFormSheet({super.key, this.batch});

  /// The batch to edit, or null to create a new one.
  final BatchModel? batch;

  /// Shows the sheet; returns true when a batch was saved.
  static Future<bool> show(BuildContext context, {BatchModel? batch}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => BatchFormSheet(batch: batch),
    );
    return saved ?? false;
  }

  @override
  ConsumerState<BatchFormSheet> createState() => _BatchFormSheetState();
}

class _BatchFormSheetState extends ConsumerState<BatchFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _capacityController;
  late int? _startMinutes;
  late int? _endMinutes;
  late bool _isActive;

  bool get _isEditing => widget.batch != null;

  @override
  void initState() {
    super.initState();
    final batch = widget.batch;
    _nameController = TextEditingController(text: batch?.name ?? '');
    _capacityController = TextEditingController(
      text: batch?.capacity?.toString() ?? '',
    );
    _startMinutes = batch?.startMinutes ?? _defaultStart();
    _endMinutes = batch?.endMinutes ?? _defaultEnd();
    _isActive = batch?.isActive ?? true;
  }

  /// Suggests a morning slot for the first batch of the day.
  int _defaultStart() => 6 * 60;

  int _defaultEnd() => 12 * 60;

  @override
  void dispose() {
    _nameController.dispose();
    _capacityController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final start = _startMinutes;
    final end = _endMinutes;
    if (start == null || end == null) {
      AppSnackBar.showError(context, 'Set both the start and the end time.');
      return;
    }
    if (end <= start) {
      AppSnackBar.showError(
        context,
        'The end time must be later than the start time.',
      );
      return;
    }

    final capacityText = _capacityController.text.trim();
    final capacity = capacityText.isEmpty ? null : int.tryParse(capacityText);

    final libraryId = ref.read(currentLibraryIdProvider);
    final batch = BatchModel(
      id: widget.batch?.id ?? '',
      libraryId: libraryId,
      name: _nameController.text,
      startMinutes: start,
      endMinutes: end,
      isActive: _isActive,
      capacity: capacity,
      sortOrder: widget.batch?.sortOrder ?? start,
    );

    final notifier = ref.read(batchesProvider.notifier);
    final saved = _isEditing
        ? await notifier.update(batch)
        : await notifier.create(batch);
    if (!mounted) return;

    if (saved) {
      AppSnackBar.show(
        context,
        _isEditing ? 'Batch updated.' : 'Batch "${batch.name.trim()}" created.',
      );
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(batchesProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not save the batch.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(
      batchesProvider.select((state) => state.isSaving),
    );

    return AppBottomSheet(
      title: _isEditing ? 'Edit batch' : 'New batch',
      subtitle:
          'Batches are the time slots of your library. Seats are shared '
          'between batches, so active batches cannot overlap.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Batch name',
                hint: 'Morning, Evening, Night shift…',
                controller: _nameController,
                validator: (value) =>
                    Validators.required(value, field: 'Batch name'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppTimeField(
                      label: 'Starts',
                      minutes: _startMinutes,
                      allowClear: false,
                      icon: Icons.play_arrow_rounded,
                      onChanged: (value) =>
                          setState(() => _startMinutes = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTimeField(
                      label: 'Ends',
                      minutes: _endMinutes,
                      allowClear: false,
                      icon: Icons.stop_rounded,
                      onChanged: (value) => setState(() => _endMinutes = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Seat limit (optional)',
                hint: 'Leave empty for no limit',
                controller: _capacityController,
                keyboardType: TextInputType.number,
                validator: (value) => Validators.optionalWholeNumber(
                  value,
                  field: 'Seat limit',
                  max: 100000,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: _isActive,
                onChanged: (value) => setState(() => _isActive = value),
                title: const Text('Active'),
                subtitle: const Text(
                  'Inactive batches keep their history but cannot receive new '
                  'allocations.',
                ),
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 16),
              AppButton(
                isLoading: isSaving,
                onPressed: _submit,
                child: Text(_isEditing ? 'Save batch' : 'Create batch'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
