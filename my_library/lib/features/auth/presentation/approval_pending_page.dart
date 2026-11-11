import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/widgets/app_button.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';

/// Screen shown while the owner's registration awaits Super Admin approval.
///
/// The owner cannot access protected library data in this state. They may sign
/// out and sign back in with Google to re-check the latest approval status.
class ApprovalPendingPage extends ConsumerWidget {
  const ApprovalPendingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Approval Pending')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.hourglass_bottom,
                size: 72,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 24),
              Text(
                'Your registration is under review',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                'We’ve received your registration for “${user?.libraryName ?? 'your library'}” '
                'and it is pending approval from the platform administrator. '
                'You will be able to use the app once approved.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (user != null) ...[
                Text(
                  'Status: ${user.approvalStatus}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Library: ${user.libraryName}',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                if (user.email.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Signed in as ${user.email}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
              const SizedBox(height: 32),
              AppButton(
                isLoading: authState.isLoading,
                onPressed: authState.isLoading
                    ? null
                    : () => ref.read(authProvider.notifier).signOut(),
                child: const Text('Sign out'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: authState.isLoading
                    ? null
                    : () => _refresh(context, ref),
                child: const Text('Check status again'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref.read(authProvider.notifier).loadCurrentUser();
    if (!context.mounted) return;
    // Reloading may change approval status; the router will redirect if it
    // moved to approved / rejected / suspended.
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Status refreshed')));
  }
}
