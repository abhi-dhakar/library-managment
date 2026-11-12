import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';

/// Minimal "add a student" form used from the seat allocation sheet.
///
/// It captures only what Phase 2.3 needs (name, mobile, optional guardian
/// number and the fee defaults suggested by the library profile). The full
/// student management screens are Phase 2.5.
class QuickAddStudentForm extends ConsumerStatefulWidget {
  const QuickAddStudentForm({
    super.key,
    required this.onCreated,
    this.batchId,
    this.defaultMonthlyFee,
    this.defaultDueDay,
    this.onCancel,
  });

  final ValueChanged<StudentModel> onCreated;
  final String? batchId;
  final double? defaultMonthlyFee;
  final int? defaultDueDay;
  final VoidCallback? onCancel;

  @override
  ConsumerState<QuickAddStudentForm> createState() =>
      _QuickAddStudentFormState();
}

class _QuickAddStudentFormState extends ConsumerState<QuickAddStudentForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _guardianController = TextEditingController();
  late final TextEditingController _feeController;
  late final TextEditingController _dueDayController;

  @override
  void initState() {
    super.initState();
    _feeController = TextEditingController(
      text: widget.defaultMonthlyFee == null
          ? ''
          : widget.defaultMonthlyFee!.toStringAsFixed(2),
    );
    _dueDayController = TextEditingController(
      text: widget.defaultDueDay?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    _guardianController.dispose();
    _feeController.dispose();
    _dueDayController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final feeText = _feeController.text.trim();
    final dueDayText = _dueDayController.text.trim();

    final student = await ref
        .read(studentsProvider.notifier)
        .create(
          fullName: _nameController.text,
          mobile: _mobileController.text,
          guardianMobile: _guardianController.text,
          batchId: widget.batchId ?? '',
          monthlyFee: feeText.isEmpty ? null : double.tryParse(feeText),
          feeDueDay: dueDayText.isEmpty ? null : int.tryParse(dueDayText),
        );
    if (!mounted) return;

    if (student != null) {
      AppSnackBar.show(context, '${student.fullName} added.');
      widget.onCreated(student);
      return;
    }

    final error = ref.read(studentsProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not add the student.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(
      studentsProvider.select((state) => state.isSaving),
    );

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Student name',
            controller: _nameController,
            validator: (value) =>
                Validators.required(value, field: 'Student name'),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Student mobile',
            controller: _mobileController,
            keyboardType: TextInputType.phone,
            validator: Validators.mobile,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Parent / guardian mobile (optional)',
            controller: _guardianController,
            keyboardType: TextInputType.phone,
            validator: Validators.optionalMobile,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Monthly fee',
                  controller: _feeController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) =>
                      Validators.optionalAmount(value, field: 'Monthly fee'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  label: 'Due day',
                  hint: '1-28',
                  controller: _dueDayController,
                  keyboardType: TextInputType.number,
                  validator: Validators.optionalDueDay,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            isLoading: isSaving,
            onPressed: _submit,
            child: const Text('Add student'),
          ),
          if (widget.onCancel != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: widget.onCancel,
              child: const Text('Cancel'),
            ),
          ],
        ],
      ),
    );
  }
}
