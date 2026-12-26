import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../l10n/generated/app_localizations.dart';
import '../shared/layout.dart';
import '../shared/ui.dart';
import 'destinations.dart';
import 'side_menu.dart';
import 'theme.dart';
import 'top_bar.dart';

/// Scaffold with the permission-filtered navigation: bottom tabs on a phone,
/// a side menu on a computer screen.
class AppShell extends ConsumerWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            SideMenu(location: location),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                children: [
                  const TopBar(),
                  const Divider(),
                  Expanded(child: child),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final l10n = AppLocalizations.of(context);
    final destinations = destinationsFor(ref.watch(permissionsProvider));
    final index = destinations.indexWhere((d) => location.startsWith(d.path));

    return Scaffold(
      body: child,
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.of(context).hairline),
          ),
        ),
        child: NavigationBar(
          selectedIndex: index < 0 ? 0 : index,
          onDestinationSelected: (i) async {
            if (await UnsavedGuard.mayLeave(context) && context.mounted) {
              context.go(destinations[i].path);
            }
          },
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label(l10n),
              ),
          ],
        ),
      ),
    );
  }
}
