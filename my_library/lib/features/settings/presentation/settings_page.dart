import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_library/app/router/app_router.dart';
import 'package:my_library/core/widgets/app_dialogs.dart';
import 'package:my_library/features/auth/domain/auth_provider.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in with Google again to continue.',
      confirmLabel: 'Sign out',
      isDestructive: true,
    );
    if (!confirmed) return;
    await ref.read(authProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.chat_outlined),
            title: const Text('WhatsApp messages'),
            subtitle: const Text('Prepare a message for students'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(AppRoutes.messaging),
          ),
          ListTile(
            leading: const Icon(Icons.assessment_outlined),
            title: const Text('Reports & exports'),
            subtitle: const Text('View and export library reports'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(AppRoutes.reports),
          ),
          ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: const Text('Library'),
            subtitle: const Text('Manage your library profile'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(AppRoutes.libraryProfile),
          ),
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Sign out'),
            onTap: () => _signOut(context, ref),
          ),
        ],
      ),
    );
  }
}
