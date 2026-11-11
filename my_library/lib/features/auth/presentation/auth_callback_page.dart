import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/features/auth/domain/auth_provider.dart';

/// Transient screen shown while the Google sign-in callback is being processed
/// and the owner's membership is loading.
///
/// The router redirect guard moves the owner onward as soon as auth state
/// settles (registration, approval-pending, dashboard, ...). If the callback
/// fails (for example the owner cancelled Google consent) the error is shown
/// with a way back to the login screen.
class AuthCallbackPage extends ConsumerWidget {
  const AuthCallbackPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (authState.error == null) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 24),
                Text(
                  'Signing you in…',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                Icon(
                  Icons.error_outline,
                  size: 64,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Sign-in could not be completed',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  authState.error!.userMessage,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () async {
                    // Retry the membership lookup. If the account has no library
                    // yet, the guard moves on to registration; otherwise it
                    // routes by approval status.
                    await ref.read(authProvider.notifier).loadCurrentUser();
                  },
                  child: const Text('Try again'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    // Drop the partial session so the guard returns to login.
                    await ref.read(authProvider.notifier).signOut();
                  },
                  child: const Text('Back to sign in'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
