import 'package:flutter/material.dart';

/// Labelled dropdown that matches [AppTextField]'s look and validates like one.
///
/// Built from [FormField] + [DropdownButton] rather than
/// `DropdownButtonFormField`, whose `value`/`initialValue` parameter has been
/// renamed across recent Flutter versions; this form works on all of them.
///
/// `value` must be one of the [items]' values (or null when the list contains a
/// "not set" item), otherwise Flutter asserts.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.icon,
    this.validator,
  });

  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? hint;
  final IconData? icon;
  final String? Function(T?)? validator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        FormField<T>(
          initialValue: value,
          validator: validator,
          builder: (field) {
            return InputDecorator(
              isEmpty: value == null,
              decoration: InputDecoration(
                hintText: hint,
                errorText: field.errorText,
                prefixIcon: icon != null ? Icon(icon) : null,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
                  value: value,
                  items: items,
                  isExpanded: true,
                  hint: hint != null ? Text(hint!) : null,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                  onChanged: (selected) {
                    field.didChange(selected);
                    onChanged?.call(selected);
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
