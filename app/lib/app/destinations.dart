import 'package:material_ui/material_ui.dart';

import '../core/auth/permissions.dart';
import '../l10n/generated/app_localizations.dart';

/// One bottom-navigation tab and the permissions that make it visible.
class AppDestination {
  const AppDestination({
    required this.path,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.anyOf = const [],
  });

  final String path;
  final IconData icon;
  final IconData selectedIcon;
  final String Function(AppLocalizations l10n) label;

  /// The tab is shown if the user holds any of these permissions.
  /// Empty means "always shown".
  final List<String> anyOf;

  bool isVisibleFor(PermissionSet permissions) =>
      anyOf.isEmpty || permissions.hasAny(anyOf);
}

/// Main navigation from docs/03-screen-inventory.md section 1.
/// Devotees see Home, My family and Menu; staff see all five as permitted.
final List<AppDestination> allDestinations = [
  AppDestination(
    path: '/home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
    label: (l) => l.navHome,
  ),
  AppDestination(
    path: '/devotees',
    icon: Icons.people_outline,
    selectedIcon: Icons.people,
    label: (l) => l.navDevotees,
    anyOf: const [Permission.devoteeRead],
  ),
  AppDestination(
    path: '/families',
    icon: Icons.family_restroom_outlined,
    selectedIcon: Icons.family_restroom,
    label: (l) => l.navFamilies,
    anyOf: const [Permission.familyRead],
  ),
  AppDestination(
    path: '/my-family',
    icon: Icons.family_restroom_outlined,
    selectedIcon: Icons.family_restroom,
    label: (l) => l.navMyFamily,
    anyOf: const [Permission.selfFamilyRead],
  ),
  AppDestination(
    path: '/map',
    icon: Icons.map_outlined,
    selectedIcon: Icons.map,
    label: (l) => l.navMap,
    anyOf: const [Permission.mapView],
  ),
  AppDestination(
    path: '/menu',
    icon: Icons.menu,
    selectedIcon: Icons.menu_open,
    label: (l) => l.navMenu,
  ),
];

/// Tabs for a user. Staff who can read families see "Families", so the
/// devotee-only "My family" tab is hidden for them.
List<AppDestination> destinationsFor(PermissionSet permissions) {
  final staffFamilies = permissions.has(Permission.familyRead);
  return [
    for (final d in allDestinations)
      if (d.isVisibleFor(permissions) &&
          !(staffFamilies && d.path == '/my-family'))
        d,
  ];
}
