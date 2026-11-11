import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_library/core/config/app_config.dart';
import 'package:my_library/core/widgets/offline_state.dart';

import 'router/app_router.dart';
import 'theme/app_theme.dart';

/// Root application widget.
///
/// Wraps the [GoRouter] in a [ProviderScope] so Riverpod is available to the
/// whole tree.
class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'my_library',
      theme: AppTheme.light,
      routerConfig: router,
      builder: (context, child) {
        // Wrap each page in an offline-aware indicator without blocking the page.
        return OfflineState(child: child ?? const SizedBox.shrink());
      },
    );
  }
}
