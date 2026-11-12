import 'package:flutter/material.dart';

import 'package:my_library/core/utils/time_format.dart';

/// Read-only field that opens the Material time picker.
///
/// Times are handled as minutes since midnight (see [TimeFormat]); passing
/// null to [onChanged] clears the value.
class AppTimeField extends StatelessWidget {
  const AppTimeField({
    super.key,
    required this.label,
    required this.minutes,
    required this.onChanged,
    this.hint,
    this.icon,
    this.errorText,
    this.allowClear = true,
  });

  final String label;
  final int? minutes;
  final ValueChanged<int?> onChanged;
  final String? hint;
  final IconData? icon;
  final String? errorText;
  final bool allowClear;

  Future<void> _pick(BuildContext context) async {
    final initial = minutes != null
        ? TimeFormat.toTimeOfDay(minutes!)
        : const TimeOfDay(hour: 8, minute: 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      onChanged(TimeFormat.fromTimeOfDay(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSet = minutes != null;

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
        InkWell(
          onTap: () => _pick(context),
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(
              prefixIcon: Icon(icon ?? Icons.schedule),
              errorText: errorText,
              suffixIcon: isSet && allowClear
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Clear',
                      onPressed: () => onChanged(null),
                    )
                  : const Icon(Icons.expand_more),
            ),
            child: Text(
              isSet ? TimeFormat.formatMinutes(minutes) : (hint ?? 'Not set'),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: isSet
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
