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
import 'package:my_library/features/seats/domain/seat_providers.dart';

/// Bulk seat generation (Phase 2.3): a prefix, a starting number, zero padding
/// and an optional batch, e.g. `A-` + 1..40 padded to 2 digits → A-01 … A-40.
class BulkGenerateSeatsSheet extends ConsumerStatefulWidget {
  const BulkGenerateSeatsSheet({super.key, this.initialBatchId});

  final String? initialBatchId;

  static Future<bool> show(BuildContext context, {String? initialBatchId}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) =>
          BulkGenerateSeatsSheet(initialBatchId: initialBatchId),
    );
    return saved ?? false;
  }

  @override
  ConsumerState<BulkGenerateSeatsSheet> createState() =>
      _BulkGenerateSeatsSheetState();
}

class _BulkGenerateSeatsSheetState
    extends ConsumerState<BulkGenerateSeatsSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _prefixController = TextEditingController(
    text: 'A-',
  );
  final TextEditingController _countController = TextEditingController(
    text: '10',
  );
  final TextEditingController _startController = TextEditingController(
    text: '1',
  );
  final TextEditingController _paddingController = TextEditingController(
    text: '2',
  );
  String? _batchId;

  @override
  void initState() {
    super.initState();
    _batchId = widget.initialBatchId;
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _countController.dispose();
    _startController.dispose();
    _paddingController.dispose();
    super.dispose();
  }

  /// Live preview of the first and last label that will be created.
  String get _preview {
    final count = int.tryParse(_countController.text.trim()) ?? 0;
    final start = int.tryParse(_startController.text.trim()) ?? 0;
    final padding = int.tryParse(_paddingController.text.trim()) ?? 0;
    if (count < 1) return 'Enter a number of seats to see a preview.';

    final prefix = _prefixController.text.trim();
    String label(int number) {
      final digits = padding > 0
          ? number.toString().padLeft(padding, '0')
          : number.toString();
      return '$prefix$digits';
    }

    if (count == 1) return 'Creates: ${label(start)}';
    return 'Creates: ${label(start)} … ${label(start + count - 1)}';
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final result = await ref
        .read(seatMatrixProvider.notifier)
        .generateSeats(
          count: int.parse(_countController.text.trim()),
          prefix: _prefixController.text,
          startNumber: int.tryParse(_startController.text.trim()) ?? 0,
          padding: int.tryParse(_paddingController.text.trim()) ?? 0,
          batchId: _batchId,
        );
    if (!mounted) return;

    if (result != null) {
      AppSnackBar.show(context, result.summary);
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(seatMatrixProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not generate seats.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(
      seatMatrixProvider.select((state) => state.isSaving),
    );
    final batches = ref.watch(batchesProvider).items;
    final theme = Theme.of(context);

    return AppBottomSheet(
      title: 'Generate seats',
      subtitle:
          'Existing labels are skipped, so it is safe to run this again after '
          'adding more rows.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Prefix',
                      hint: 'A-',
                      controller: _prefixController,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      label: 'How many',
                      controller: _countController,
                      keyboardType: TextInputType.number,
                      validator: Validators.seatCount,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Start at',
                      controller: _startController,
                      keyboardType: TextInputType.number,
                      validator: (value) => Validators.optionalWholeNumber(
                        value,
                        field: 'Starting number',
                        max: 100000,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      label: 'Digits',
                      hint: '2',
                      controller: _paddingController,
                      keyboardType: TextInputType.number,
                      validator: (value) => Validators.optionalWholeNumber(
                        value,
                        field: 'Digits',
                        max: 6,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _preview,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              AppDropdown<String?>(
                label: 'Restrict these seats to a batch',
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
              const SizedBox(height: 20),
              AppButton(
                isLoading: isSaving,
                onPressed: _submit,
                child: const Text('Generate seats'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
