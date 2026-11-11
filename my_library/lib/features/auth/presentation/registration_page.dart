import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/app/router/app_router.dart';
import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';

/// Registration (onboarding) screen for a signed-in Google account.
///
/// Google sign-in proves the owner's identity; registration captures what the
/// platform needs to create the library. The owner enters the library name and
/// (optional) contact mobile number, then submits. The trusted backend RPC
/// `register_owner` derives the user, name, email and avatar from the verified
/// Google session — none of those are trusted from this form.
///
/// The registration is stored with `pending` approval status.
class RegistrationPage extends ConsumerStatefulWidget {
  const RegistrationPage({super.key});

  @override
  ConsumerState<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends ConsumerState<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _libraryNameController = TextEditingController();
  final _mobileController = TextEditingController();

  @override
  void dispose() {
    _libraryNameController.dispose();
    _mobileController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    await ref
        .read(authProvider.notifier)
        .registerOwner(
          libraryName: _libraryNameController.text.trim(),
          mobile: _mobileController.text.trim(),
        );

    if (!mounted) return;
    final state = ref.read(authProvider);
    if (state.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(state.error!.userMessage)));
      return;
    }

    // Registration stored as pending; the router redirect guard takes over and
    // lands the owner on the approval-pending screen.
    context.go(AppRoutes.approvalPending);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final email = authState.accountEmail.isNotEmpty
        ? authState.accountEmail
        : (authState.user?.email ?? '');
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Register Library'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: authState.isLoading
                ? null
                : () => ref.read(authProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Register your library',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Signed in as ${email.isNotEmpty ? email : 'your Google account'}.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  AppTextField(
                    label: 'Library name',
                    hint: 'e.g. City Study Library',
                    controller: _libraryNameController,
                    validator: (v) =>
                        Validators.required(v, field: 'Library name'),
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    label: 'Mobile number (optional)',
                    hint: 'e.g. +91 98765 43210',
                    keyboardType: TextInputType.phone,
                    controller: _mobileController,
                    validator: Validators.optionalMobile,
                    prefixIcon: Icons.phone,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Used only for contact. You sign in with Google — no OTP '
                    'is sent.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  AppButton(
                    isLoading: authState.isLoading,
                    onPressed: authState.isLoading ? null : _submit,
                    child: const Text('Submit for approval'),
                  ),
                  const SizedBox(height: 16),
                  if (authState.error != null) ...[
                    Text(
                      authState.error!.userMessage,
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    'Your registration will be reviewed by the platform '
                    'administrator before you can use the app.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
