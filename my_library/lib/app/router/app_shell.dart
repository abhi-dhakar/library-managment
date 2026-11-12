import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Bottom tab-bar shell for the approved owner area.
///
/// Wraps the main destinations in a [StatefulNavigationShell] so each
/// tab keeps its own back stack: switching tabs never loses scroll position
/// or an open sub-page, and re-tapping the active tab pops it back to its
/// root. Auth / status screens (login, register, approval, …) live outside
/// this shell and never show the tab bar.
///
/// Tab order matches the router branches in `app_router.dart`:
/// Home → Students → Seats → Batches → Fees → Library.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onDestinationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_alt_outlined),
            selectedIcon: Icon(Icons.people_alt_rounded),
            label: 'Students',
          ),
          NavigationDestination(
            icon: Icon(Icons.chair_alt_outlined),
            selectedIcon: Icon(Icons.chair_alt_rounded),
            label: 'Seats',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule_rounded),
            label: 'Batches',
          ),
          NavigationDestination(
            icon: Icon(Icons.currency_rupee_outlined),
            selectedIcon: Icon(Icons.currency_rupee_rounded),
            label: 'Fees',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront_rounded),
            label: 'Library',
          ),
        ],
      ),
    );
  }
}
