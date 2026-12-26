import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../core/auth/permissions.dart';
import '../core/deletion/deletion_providers.dart';
import '../core/requests/request_providers.dart';
import '../l10n/generated/app_localizations.dart';
import '../shared/ui.dart';
import 'destinations.dart';
import 'menu_tools.dart';
import 'theme.dart';

/// Navigation for computer screens: the tabs, then every tool the user may
/// open, with the number of items waiting for review.
class SideMenu extends ConsumerWidget {
  const SideMenu({required this.location, super.key});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final permissions = ref.watch(permissionsProvider);
    final tabs = destinationsFor(permissions);
    final tools = menuToolsFor(permissions);
    final reviews =
        permissions.hasAny([
          Permission.registrationReview,
          Permission.changeRequestReview,
        ])
        ? ref.watch(reviewCountsProvider).value
        : null;
    final deletions = permissions.has(Permission.devoteeErase)
        ? ref.watch(deletionCountProvider).value
        : null;
    final waiting = {
      '/menu/registrations': reviews?.registrations ?? 0,
      '/menu/change-requests': reviews?.changes ?? 0,
      '/menu/deletion-requests': deletions ?? 0,
    };
    bool isAt(String path) => location == path || location.startsWith('$path/');
    final tool = tools.where((t) => isAt(t.path)).firstOrNull;

    Widget item({
      required String path,
      required IconData icon,
      required String label,
      required bool selected,
    }) {
      final count = waiting[path] ?? 0;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: ListTile(
          key: Key('side-$path'),
          dense: true,
          visualDensity: VisualDensity.compact,
          minVerticalPadding: 4,
          minTileHeight: 44,
          horizontalTitleGap: 12,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.control)),
          ),
          leading: Icon(
            icon,
            size: 20,
            color: selected ? theme.colorScheme.primary : null,
          ),
          title: Text(label, style: theme.textTheme.titleSmall),
          trailing: count > 0 ? Badge(label: Text('$count')) : null,
          selected: selected,
          onTap: () async {
            if (await UnsavedGuard.mayLeave(context) && context.mounted) {
              context.go(path);
            }
          },
        ),
      );
    }

    return Material(
      key: const Key('side-menu'),
      color: theme.colorScheme.surfaceContainerLowest,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 256,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                child: Text(l10n.appTitle, style: theme.textTheme.titleLarge),
              ),
              for (final d in tabs)
                item(
                  path: d.path,
                  icon: d.icon,
                  label: d.label(l10n),
                  selected: isAt(d.path) && tool == null,
                ),
              if (tools.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  child: Divider(),
                ),
                for (final t in tools)
                  item(
                    path: t.path,
                    icon: t.icon,
                    label: t.label(l10n),
                    selected: t == tool,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
