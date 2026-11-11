import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'dart:async';

import 'package:my_library/core/utils/validators.dart';
import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/core/widgets/app_text_field.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';

/// OTP verification screen.
///
/// Used for two entry points:
/// - [registration]: after the owner submits the registration form, Supabase
///   sends the SMS OTP and this screen verifies it, then calls the trusted
///   backend RPC to create profile + library + pending membership.
/// - [sign-in]: an existing owner enters their mobile number, receives an OTP,
///   and this screen verifies it and loads their existing membership so the
///   router can redirect by approval status.
///
/// Registration details (`libraryName`, `ownerName`) are only required for the
/// registration entry point.
class OtpVerificationPage extends ConsumerStatefulWidget {
  const OtpVerificationPage({
    super.key,
    required this.phone,
    this.isRegistration = false,
    this.libraryName = '',
    this.ownerName = '',
  });

  /// Phone number the OTP was sent to.
  final String phone;

  /// Whether this is the registration flow (true) or sign-in flow (false).
  final bool isRegistration;

  /// Library name entered by the owner on the registration screen.
  final String libraryName;

  /// Owner full name entered by the owner on the registration screen.
  final String ownerName;

  @override
  ConsumerState<OtpVerificationPage> createState() =>
      _OtpVerificationPageState();
}

class _OtpVerificationPageState extends ConsumerState<OtpVerificationPage> {
  final _otpController = TextEditingController();
  int _resendSeconds = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendSeconds = 30;
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_resendSeconds > 0) {
          _resendSeconds--;
        } else {
          _resendTimer?.cancel();
        }
      });
    });
  }

  Future<void> _resendOtp() async {
    if (_resendSeconds > 0) return;
    await ref.read(authRepositoryProvider).sendOtp(widget.phone);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('OTP sent again')));
    _startResendTimer();
  }

  Future<void> _verify() async {
    final otp = _otpController.text.trim();
    final error = Validators.otp(otp);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    final notifier = ref.read(authProvider.notifier);
    try {
      if (widget.isRegistration) {
        // Registration: verify OTP + trusted backend RPC creates profile +
        // library + pending membership (user_id derived from auth.uid()).
        await notifier.registerOwner(
          libraryName: widget.libraryName,
          ownerFullName: widget.ownerName,
          phone: widget.phone,
          otp: otp,
        );
      } else {
        // Sign in: verify OTP only, then load existing membership.
        await notifier.verifyOtp(widget.phone, otp);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
      return;
    }

    if (!mounted) return;
    // Whether registering or signing in, the auth provider now holds the
    // user. Route based on approval status via GoRouter so the redirect guard
    // lands the user on the correct screen (dashboard / approval-pending /
    // rejected / suspended).
    final status = ref.read(authProvider).user?.approvalStatus;
    final target = switch (status) {
      'approved' => '/dashboard',
      'rejected' => '/rejected',
      'suspended' => '/suspended',
      'pending' || null => '/approval-pending',
      _ => '/approval-pending',
    };
    GoRouter.of(context).go(target);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final buttonLabel = widget.isRegistration
        ? 'Verify & Register'
        : 'Verify & Sign in';

    return Scaffold(
      appBar: AppBar(title: const Text('Verify OTP')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Verify your mobile',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'A code was sent to ${widget.phone}. Enter it below.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              AppTextField(
                label: 'OTP code',
                hint: '123456',
                controller: _otpController,
                keyboardType: TextInputType.number,
                validator: Validators.otp,
                prefixIcon: Icons.sms,
              ),
              const SizedBox(height: 16),
              AppButton(
                isLoading: authState.isLoading,
                onPressed: authState.isLoading ? null : _verify,
                child: Text(buttonLabel),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("Didn't receive the code? "),
                  TextButton(
                    onPressed: (_resendSeconds > 0 || authState.isLoading)
                        ? null
                        : _resendOtp,
                    child: _resendSeconds > 0
                        ? Text('Resend in $_resendSeconds s')
                        : const Text('Resend OTP'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (authState.error != null) ...[
                Text(
                  authState.error!.userMessage,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
              ],
              TextButton(
                onPressed: authState.isLoading
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
