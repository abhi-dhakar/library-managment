import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:my_library/core/utils/money_format.dart';
import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_bottom_sheet.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_dropdown.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/batches/domain/batch_provider.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';

/// Add or edit a student (Phase 2.5).
///
/// Every field of the spec is here: name and mobile are required; guardian
/// mobile, address, batch, monthly fee, due day, joining date and notes are
/// optional. The status is deliberately absent — a student is activated or
/// deactivated from the profile sheet, never by editing a field, so the
/// departure bookkeeping stays trustworthy.
class StudentFormSheet extends ConsumerStatefulWidget {
  const StudentFormSheet({super.key, this.student, this.initialBatchId});

  /// Null when adding a new student.
  final StudentModel? student;
  final String? initialBatchId;

  bool get isEditing => student != null;

  static Future<bool> show(
    BuildContext context, {
    StudentModel? student,
    String? initialBatchId,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StudentFormSheet(
        student: student,
        initialBatchId: initialBatchId,
      ),
    );
    return saved ?? false;
  }

  @override
  ConsumerState<StudentFormSheet> createState() => _StudentFormSheetState();
}

class _StudentFormSheetState extends ConsumerState<StudentFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _mobileController;
  late final TextEditingController _guardianController;
  late final TextEditingController _addressController;
  late final TextEditingController _feeController;
  late final TextEditingController _dueDayController;
  late final TextEditingController _notesController;

  late String? _batchId;
  late DateTime _joinedOn;

  @override
  void initState() {
    super.initState();
    final student = widget.student;
    _nameController = TextEditingController(text: student?.fullName ?? '');
    _mobileController = TextEditingController(text: student?.mobile ?? '');
    _guardianController = TextEditingController(
      text: student?.guardianMobile ?? '',
    );
    _addressController = TextEditingController(text: student?.address ?? '');
    _feeController = TextEditingController(
      text: student?.monthlyFee == null
          ? ''
          : student!.monthlyFee!.toStringAsFixed(2),
    );
    _dueDayController = TextEditingController(
      text: student?.feeDueDay?.toString() ?? '',
    );
    _notesController = TextEditingController(text: student?.notes ?? '');
    _batchId = student?.batchId ?? widget.initialBatchId;
    _joinedOn = student?.joinedOn ?? DateTime.now();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    _guardianController.dispose();
    _addressController.dispose();
    _feeController.dispose();
    _dueDayController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickJoiningDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _joinedOn,
      firstDate: DateTime(now.year - 10),
      lastDate: now,
      helpText: 'Joining date',
    );
    if (picked != null) setState(() => _joinedOn = picked);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final monthlyFee = MoneyFormat.parse(_feeController.text);
    final dueDayText = _dueDayController.text.trim();
    final feeDueDay = dueDayText.isEmpty ? null : int.tryParse(dueDayText);

    final notifier = ref.read(studentDirectoryProvider.notifier);
    final existing = widget.student;

    final bool saved;
    if (existing == null) {
      final created = await notifier.addStudent(
        fullName: _nameController.text,
        mobile: _mobileController.text,
        guardianMobile: _guardianController.text,
        batchId: _batchId ?? '',
        monthlyFee: monthlyFee,
        feeDueDay: feeDueDay,
        joinedOn: _joinedOn,
      );
      saved = created != null;
    } else {
      saved = await notifier.updateStudent(
        existing.copyWith(
          fullName: _nameController.text.trim(),
          mobile: _mobileController.text.trim(),
          guardianMobile: _guardianController.text.trim(),
          address: _addressController.text.trim(),
          batchId: _batchId,
          clearBatch: _batchId == null,
          monthlyFee: monthlyFee,
          clearMonthlyFee: monthlyFee == null,
          feeDueDay: feeDueDay,
          clearFeeDueDay: feeDueDay == null,
          notes: _notesController.text.trim(),
          joinedOn: _joinedOn,
        ),
      );
    }
    if (!mounted) return;

    if (saved) {
      AppSnackBar.show(
        context,
        existing == null
            ? '${_nameController.text.trim()} added.'
            : '${_nameController.text.trim()} updated.',
      );
      Navigator.of(context).pop(true);
      return;
    }

    final error = ref.read(studentDirectoryProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not save the student.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      studentDirectoryProvider.select((state) => state.isSaving),
    );
    final batches = ref.watch(activeBatchesProvider);
    final batchIds = batches.map((batch) => batch.id).toSet();
    final safeBatchId = _batchId != null && batchIds.contains(_batchId)
        ? _batchId
        : null;

    return AppBottomSheet(
      title: widget.isEditing ? 'Edit student' : 'Add student',
      subtitle: widget.isEditing
          ? 'Name and mobile are required. Everything else is optional.'
          : 'Only the name and the mobile number are required.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Student name',
                controller: _nameController,
                prefixIcon: Icons.person_rounded,
                validator: (value) =>
                    Validators.required(value, field: 'Student name'),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Student mobile',
                controller: _mobileController,
                keyboardType: TextInputType.phone,
                prefixIcon: Icons.phone_rounded,
                validator: Validators.mobile,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Parent / guardian mobile (optional)',
                controller: _guardianController,
                keyboardType: TextInputType.phone,
                prefixIcon: Icons.family_restroom_rounded,
                validator: Validators.optionalMobile,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Address (optional)',
                controller: _addressController,
                keyboardType: TextInputType.streetAddress,
                prefixIcon: Icons.home_rounded,
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickJoiningDate,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.event_rounded),
                  ),
                  child: Text(
                    'Joined on ${DateFormat('dd MMM yyyy').format(_joinedOn)}',
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              AppDropdown<String?>(
                label: 'Batch (optional)',
                icon: Icons.schedule_rounded,
                value: safeBatchId,
                hint: batches.isEmpty ? 'No batches yet' : 'Not assigned',
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Not assigned'),
                  ),
                  for (final batch in batches)
                    DropdownMenuItem<String?>(
                      value: batch.id,
                      child: Text(
                        '${batch.name} • ${batch.timeRangeLabel}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _batchId = value),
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
              const SizedBox(height: 4),
              Text(
                'The due day is the day of the month this fee is billed. It '
                'must exist in every month, so it stays between 1 and 28.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Notes (optional)',
                controller: _notesController,
                keyboardType: TextInputType.multiline,
                prefixIcon: Icons.notes_rounded,
              ),
              const SizedBox(height: 20),
              AppButton(
                isLoading: isSaving,
                onPressed: _submit,
                child: Text(widget.isEditing ? 'Save changes' : 'Add student'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
