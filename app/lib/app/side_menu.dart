import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../core/auth/permissions.dart';
import '../core/deletion/deletion_providers.dart';
import '../core/requests/request_providers.dart';
import '../core/settings/display_prefs.dart';
import '../l10n/generated/app_localizations.dart';
import '../shared/ui.dart';
import 'destinations.dart';
import 'menu_tools.dart';
import 'theme.dart';

/// Navigation for computer screens: the tabs, then every tool the user may
/// open by group, with the number of items waiting for review. It folds to a
/// strip of icons. The account part of the Menu tab is in the top bar.
class SideMenu extends ConsumerWidget {
  const SideMenu({required this.location, super.key});

  final String location;

  static const _open = 252.0;
  static const _closed = 72.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final permissions = ref.watch(permissionsProvider);
    final folded = ref.watch(displayPrefsProvider.select((p) => p.menuFolded));
    final tabs = destinationsFor(permissions).where((d) => d.path != '/menu');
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

    return Material(
      key: const Key('side-menu'),
      color: c.card,
      child: SafeArea(
        right: false,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: folded ? _closed : _open,
          // While it opens and closes the rows keep their full width, so
          // no text wraps on the way.
          child: ClipRect(
            child: OverflowBox(
              alignment: AlignmentDirectional.topStart,
              minWidth: folded ? _closed : _open,
              maxWidth: folded ? _closed : _open,
              child: Column(
                children: [
                  _Brand(
                    folded: folded,
                    onFold: () => ref
                        .read(displayPrefsProvider.notifier)
                        .setMenuFolded(!folded),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final d in tabs)
                          _Item(
                            path: d.path,
                            icon: isAt(d.path) ? d.selectedIcon : d.icon,
                            label: d.label(l10n),
                            selected: isAt(d.path),
                            folded: folded,
                          ),
                        for (final g in ToolGroup.values)
                          if (tools.any((t) => t.group == g)) ...[
                            if (folded)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Divider(),
                              )
                            else
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  14,
                                  12,
                                  4,
                                ),
                                child: Text(
                                  g.label(l10n),
                                  style: Theme.of(context).textTheme.labelSmall!
                                      .copyWith(
                                        color: c.muted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                            for (final t in tools)
                              if (t.group == g)
                                _Item(
                                  path: t.path,
                                  icon: t.icon,
                                  label: t.label(l10n),
                                  selected: isAt(t.path),
                                  folded: folded,
                                  count: waiting[t.path] ?? 0,
                                ),
                          ],
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.folded, required this.onFold});

  final bool folded;
  final VoidCallback onFold;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final fold = IconButton(
      key: const Key('side-fold'),
      tooltip: folded ? l10n.menuUnfold : l10n.menuFold,
      icon: Icon(folded ? Icons.menu : Icons.menu_open, size: 20),
      onPressed: onFold,
    );
    if (folded) return SizedBox(height: 64, child: Center(child: fold));
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.only(left: 18, right: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.location_on, size: 20, color: c.onAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.appTitle,
                maxLines: 1,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            fold,
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.path,
    required this.icon,
    required this.label,
    required this.selected,
    required this.folded,
    this.count = 0,
  });

  final String path;
  final IconData icon;
  final String label;
  final bool selected;
  final bool folded;
  final int count;

  @override
  Widget build(BuildContext context) => _Row(
    key: Key('side-$path'),
    icon: icon,
    label: label,
    selected: selected,
    folded: folded,
    count: count,
    onTap: () async {
      if (await UnsavedGuard.mayLeave(context) && context.mounted) {
        context.go(path);
      }
    },
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.folded,
    required this.onTap,
    this.selected = false,
    this.count = 0,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool folded;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final colour = selected ? c.onAccentContainer : c.text2;
    final mark = Icon(icon, size: 20, color: colour);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? c.accentContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Semantics(
            selected: selected,
            button: true,
            child: SizedBox(
              height: 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    if (folded && count > 0)
                      Badge(smallSize: 8, child: mark)
                    else
                      mark,
                    if (!folded) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall!
                              .copyWith(
                                color: selected ? c.onAccentContainer : c.text,
                                fontWeight: selected ? FontWeight.w600 : null,
                              ),
                        ),
                      ),
                      if (count > 0) Badge(label: Text('$count')),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return folded
        ? Tooltip(
            message: count > 0 ? '$label ($count)' : label,
            preferBelow: false,
            child: row,
          )
        : row;
  }
}
