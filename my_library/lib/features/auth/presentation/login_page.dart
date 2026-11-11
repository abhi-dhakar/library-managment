import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';

/// Sign-in screen for existing owners.
///
/// Phase 1 sign-in reuses the same OTP flow: the owner enters their mobile
/// number, receives an OTP, and is verified. On success the router redirects
/// based on their stored approval status.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Welcome back',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Enter your mobile number to sign in.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              AppTextField(
                label: 'Mobile number',
                hint: 'e.g. +91 98765 43210',
                keyboardType: TextInputType.phone,
                controller: _phoneController,
                validator: (v) => Validators.mobile(v),
                prefixIcon: Icons.phone,
              ),
              const SizedBox(height: 24),
              AppButton(
                isLoading: authState.isLoading,
                onPressed: authState.isLoading
                    ? null
                    : () => _sendOtp(context),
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
                onPressed: authState.isLoading ? null : () => _register(context),
                child: const Text("Don't have an account? Register"),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _sendOtp(BuildContext context) {
    final phone = _phoneController.text.trim();
    final error = Validators.mobile(phone);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    ref.read(authRepositoryProvider).sendOtp(phone);
    if (!mounted) return;
    Navigator.of(context).pushNamed(
      '/verify-otp',
      queryParameters: {'phone': phone},
      extra: {'isRegistration': false},
    );
  }

  void _register(BuildContext context) {
    Navigator.of(context).pushNamed('/register');
  }
}
