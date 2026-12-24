import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../l10n/generated/app_localizations.dart';
import 'destinations.dart';
import 'page_width.dart';
import 'side_menu.dart';

/// Scaffold with the permission-filtered navigation: bottom tabs on a phone,
/// a side menu on a computer screen.
class AppShell extends ConsumerWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      return Scaffold(
        body: Row(
          children: [
            SideMenu(location: location),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }
    final l10n = AppLocalizations.of(context);
    final destinations = destinationsFor(ref.watch(permissionsProvider));
    final index = destinations.indexWhere((d) => location.startsWith(d.path));

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (i) => context.go(destinations[i].path),
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label(l10n),
            ),
        ],
      ),
    );
  }
}

/// Placeholder body for tabs whose module is not built yet.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    required this.title,
    required this.module,
    super.key,
  });

  final String title;
  final String module;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n.placeholderModule(module),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }
}
