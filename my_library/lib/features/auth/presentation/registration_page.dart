import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/core/errors/failure.dart';
import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';

/// Registration screen: owner enters library name, owner name, and mobile
/// number, then taps "Send OTP". Supabase sends the OTP via SMS and the owner
/// continues to the OTP verification screen.
class RegistrationPage extends ConsumerStatefulWidget {
  const RegistrationPage({super.key});

  @override
  ConsumerState<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends ConsumerState<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _libraryNameController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _mobileController = TextEditingController();

  @override
  void dispose() {
    _libraryNameController.dispose();
    _ownerNameController.dispose();
    _mobileController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!_formKey.currentState!.validate()) return;

    try {
      // Send the OTP via Supabase Auth SMS provider.
      await ref
          .read(authRepositoryProvider)
          .sendOtp(_mobileController.text.trim());
    } on Failure catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.userMessage)));
      return;
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }

    if (!mounted) return;

    // Carry the registration details to the OTP screen so the trusted backend
    // RPC can create the profile + library after verification. These are
    // supplied by the owner in this form, not derived from the client.
    final uri = Uri(
      path: '/verify-otp',
      queryParameters: {
        'phone': _mobileController.text.trim(),
        'library_name': _libraryNameController.text.trim(),
        'owner_name': _ownerNameController.text.trim(),
      },
    );
    if (!mounted) return;
    GoRouter.of(context).go(uri.toString(), extra: {'isRegistration': true});
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Register Library')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Register your library',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Enter your library and owner details to get started.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                  label: 'Owner name',
                  hint: 'Your full name',
                  controller: _ownerNameController,
                  validator: (v) => Validators.required(v, field: 'Owner name'),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Mobile number',
                  hint: 'e.g. +91 98765 43210',
                  keyboardType: TextInputType.phone,
                  controller: _mobileController,
                  validator: Validators.mobile,
                  prefixIcon: Icons.phone,
                ),
                const SizedBox(height: 24),
                AppButton(
                  isLoading: authState.isLoading,
                  onPressed: authState.isLoading ? null : _sendOtp,
                  child: const Text('Send OTP'),
                ),
                const SizedBox(height: 16),
                if (authState.error != null) ...[
                  Text(
                    authState.error!.userMessage,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                ],
                TextButton(
                  onPressed: authState.isLoading
                      ? null
                      : () => _signIn(context),
                  child: const Text('Already have an account? Sign in'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _signIn(BuildContext context) {
    GoRouter.of(context).go('/login');
  }
}
