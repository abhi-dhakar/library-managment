import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/students/domain/student_model.dart';
import 'package:my_library/features/students/domain/student_providers.dart';
import 'package:my_library/features/students/presentation/quick_add_student_form.dart';

/// Searchable student chooser with an inline "add a student" form.
///
/// Used when allocating a seat: the owner either picks an existing student or
/// creates one without leaving the allocation flow.
class StudentPicker extends ConsumerStatefulWidget {
  const StudentPicker({
    super.key,
    required this.onSelected,
    this.selected,
    this.batchId,
    this.defaultMonthlyFee,
    this.defaultDueDay,
  });

  final ValueChanged<StudentModel> onSelected;
  final StudentModel? selected;

  /// Batch the seat belongs to; used as the new student's default batch.
  final String? batchId;
  final double? defaultMonthlyFee;
  final int? defaultDueDay;

  @override
  ConsumerState<StudentPicker> createState() => _StudentPickerState();
}

class _StudentPickerState extends ConsumerState<StudentPicker> {
  bool _showAddForm = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = widget.selected;

    if (selected != null) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Text(
              selected.fullName.isEmpty ? '?' : selected.fullName[0].toUpperCase(),
              style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
            ),
          ),
          title: Text(selected.fullName),
          subtitle: Text(selected.mobile),
          trailing: TextButton(
            onPressed: () => setState(() => _showAddForm = false),
            child: const Text('Change'),
          ),
        ),
      );
    }

    final searchState = ref.watch(studentsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Student',
          hint: 'Search by name or mobile',
          prefixIcon: Icons.search_rounded,
          onChanged: (value) => ref
              .read(studentsProvider.notifier)
              .search(query: value, activeOnly: true),
        ),
        const SizedBox(height: 8),
        if (searchState.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: LoadingState(),
          )
        else if (searchState.error != null)
          ErrorState(
            message: searchState.error!.userMessage,
            onRetry: () => ref
                .read(studentsProvider.notifier)
                .search(activeOnly: true),
          )
        else if (searchState.students.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No active student matches. Add one below — full student '
              'management arrives in Phase 2.5.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          SizedBox(
            height: 220,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: searchState.students.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final student = searchState.students[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(student.fullName),
                  subtitle: Text(student.mobile),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => widget.onSelected(student),
                );
              },
            ),
          ),
        const SizedBox(height: 8),
        if (_showAddForm)
          QuickAddStudentForm(
            batchId: widget.batchId,
            defaultMonthlyFee: widget.defaultMonthlyFee,
            defaultDueDay: widget.defaultDueDay,
            onCreated: widget.onSelected,
            onCancel: () => setState(() => _showAddForm = false),
          )
        else
          OutlinedButton.icon(
            onPressed: () => setState(() => _showAddForm = true),
            icon: const Icon(Icons.person_add_alt_rounded),
            label: const Text('Add a new student'),
          ),
      ],
    );
  }
}
