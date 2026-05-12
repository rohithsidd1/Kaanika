import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.child});
  final Widget child;

  static const _tabs = [
    (label: 'Projects', icon: Icons.folder_outlined, selectedIcon: Icons.folder, route: '/projects'),
    (label: 'Tasks', icon: Icons.check_circle_outline, selectedIcon: Icons.check_circle, route: '/tasks'),
    (label: 'Contacts', icon: Icons.contacts_outlined, selectedIcon: Icons.contacts, route: '/contacts'),
    (label: 'Catalogs', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book, route: '/catalogs'),
    (label: 'Gifts', icon: Icons.card_giftcard_outlined, selectedIcon: Icons.card_giftcard, route: '/gifts'),
  ];

  int _indexFor(String location) {
    for (var i = 0; i < _tabs.length; i++) {
      if (location.startsWith(_tabs[i].route)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = _indexFor(location);

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => context.go(_tabs[i].route),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.selectedIcon),
              label: t.label,
            ),
        ],
      ),
    );
  }
}
