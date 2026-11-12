import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_snackbar.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/core/widgets/app_time_field.dart';
import 'package:my_library/core/widgets/error_state.dart';
import 'package:my_library/core/widgets/loading_state.dart';
import 'package:my_library/features/library_profile/domain/library_profile_model.dart';
import 'package:my_library/features/library_profile/domain/library_profile_provider.dart';

/// Library profile and setup (Phase 2.1): name, address, contact number,
/// operating hours, seat capacity and the fee defaults Phase 3 will use.
class LibraryProfilePage extends ConsumerStatefulWidget {
  const LibraryProfilePage({super.key});

  @override
  ConsumerState<LibraryProfilePage> createState() =>
      _LibraryProfilePageState();
}

class _LibraryProfilePageState extends ConsumerState<LibraryProfilePage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _capacityController = TextEditingController();
  final TextEditingController _feeController = TextEditingController();
  final TextEditingController _dueDayController = TextEditingController();

  int? _openingMinutes;
  int? _closingMinutes;

  /// Guard so an in-progress edit is not overwritten by a background reload.
  String? _loadedProfileId;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(libraryProfileProvider).profile;
    if (profile != null) _syncFrom(profile);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _mobileController.dispose();
    _capacityController.dispose();
    _feeController.dispose();
    _dueDayController.dispose();
    super.dispose();
  }

  void _syncFrom(LibraryProfile profile) {
    _loadedProfileId = profile.id;
    _nameController.text = profile.name;
    _addressController.text = profile.address;
    _mobileController.text = profile.contactMobile;
    _capacityController.text = profile.totalSeatCapacity?.toString() ?? '';
    _feeController.text = profile.defaultMonthlyFee == null
        ? ''
        : profile.defaultMonthlyFee!.toStringAsFixed(2);
    _dueDayController.text = profile.defaultFeeDueDay?.toString() ?? '';
    _openingMinutes = profile.openingMinutes;
    _closingMinutes = profile.closingMinutes;
  }

  LibraryProfile _fromForm(LibraryProfile profile) {
    return profile.copyWith(
      name: _nameController.text,
      address: _addressController.text,
      contactMobile: _mobileController.text,
      openingMinutes: _openingMinutes,
      clearOpening: _openingMinutes == null,
      closingMinutes: _closingMinutes,
      clearClosing: _closingMinutes == null,
      totalSeatCapacity: int.tryParse(_capacityController.text.trim()),
      clearCapacity: _capacityController.text.trim().isEmpty,
      defaultMonthlyFee: double.tryParse(_feeController.text.trim()),
      clearMonthlyFee: _feeController.text.trim().isEmpty,
      defaultFeeDueDay: int.tryParse(_dueDayController.text.trim()),
      clearDueDay: _dueDayController.text.trim().isEmpty,
    );
  }

  Future<void> _save(LibraryProfile profile) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final updated = _fromForm(profile);
    if (updated.hasOperatingHours &&
        updated.closingMinutes! <= updated.openingMinutes!) {
      AppSnackBar.showError(
        context,
        'The closing time must be later than the opening time.',
      );
      return;
    }

    final saved = await ref.read(libraryProfileProvider.notifier).save(updated);
    if (!mounted) return;

    if (saved) {
      AppSnackBar.show(context, 'Library profile saved.');
      return;
    }
    final error = ref.read(libraryProfileProvider).error;
    AppSnackBar.showError(
      context,
      error?.userMessage ?? 'Could not save the library profile.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(libraryProfileProvider);

    // Fill the form the first time the profile arrives.
    ref.listen(libraryProfileProvider, (previous, next) {
      final profile = next.profile;
      if (profile != null && profile.id != _loadedProfileId) {
        setState(() => _syncFrom(profile));
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library profile'),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: state.isLoading
                ? null
                : () => ref.read(libraryProfileProvider.notifier).load(),
          ),
        ],
      ),
      body: SafeArea(child: _buildBody(context, state, theme)),
    );
  }

  Widget _buildBody(
    BuildContext context,
    LibraryProfileState state,
    ThemeData theme,
  ) {
    final profile = state.profile;

    if (profile == null) {
      if (state.error != null) {
        return ErrorState(
          message: state.error!.userMessage,
          onRetry: () => ref.read(libraryProfileProvider.notifier).load(),
        );
      }
      return const LoadingState(message: 'Loading your library…');
    }

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (profile.createdAt != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Registered ${DateFormat.yMMMd().format(profile.createdAt!)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          AppTextField(
            label: 'Library name',
            controller: _nameController,
            validator: (value) =>
                Validators.required(value, field: 'Library name'),
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Address',
            hint: 'Street, area, city',
            controller: _addressController,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Contact mobile (optional)',
            controller: _mobileController,
            keyboardType: TextInputType.phone,
            validator: Validators.optionalMobile,
          ),
          const SizedBox(height: 20),
          Text('Operating hours', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTimeField(
                  label: 'Opens',
                  minutes: _openingMinutes,
                  icon: Icons.wb_sunny_outlined,
                  onChanged: (value) => setState(() => _openingMinutes = value),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTimeField(
                  label: 'Closes',
                  minutes: _closingMinutes,
                  icon: Icons.nightlight_round,
                  onChanged: (value) => setState(() => _closingMinutes = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Capacity', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Total seats (optional)',
            hint: 'Leave empty for no limit',
            controller: _capacityController,
            keyboardType: TextInputType.number,
            validator: (value) => Validators.optionalWholeNumber(
              value,
              field: 'Total seats',
              max: 100000,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Seat creation stops once this many seats exist. Batches divide the '
            'same seats into time slots.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Text('Fee defaults', style: theme.textTheme.headlineSmall),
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
          const SizedBox(height: 8),
          Text(
            'Suggested values applied to new students. The fee ledger itself '
            'arrives in Phase 3.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          AppButton(
            isLoading: state.isSaving,
            onPressed: () => _save(profile),
            child: const Text('Save profile'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
