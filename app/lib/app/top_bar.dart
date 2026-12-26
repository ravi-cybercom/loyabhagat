import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/auth_providers.dart';
import '../core/auth/permissions.dart';
import '../core/devotee/devotee_models.dart';
import '../core/devotee/devotee_providers.dart';
import '../core/devotee/devotee_search.dart';
import '../core/geo/geo_models.dart' show localName;
import '../features/admin/access_labels.dart';
import '../features/geography/geo_widgets.dart' show languageOf;
import '../features/menu/menu_screen.dart' show confirmSignOut;
import '../l10n/generated/app_localizations.dart';
import '../shared/theme_switch.dart';
import '../shared/ui.dart';
import 'destinations.dart';
import 'menu_tools.dart';
import 'theme.dart';

/// Above every page on a computer: search from anywhere, the theme and the
/// user's account.
class TopBar extends StatelessWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.of(context).card,
    child: const SizedBox(
      height: 64,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox(width: 480, child: _Search()),
              ),
            ),
            SizedBox(width: 16),
            ThemeButton(),
            SizedBox(width: 8),
            _Account(),
          ],
        ),
      ),
    ),
  );
}

/// What a search can lead to.
class _Hit {
  const _Hit({
    required this.path,
    required this.icon,
    required this.title,
    this.detail,
    this.devotee,
  });

  final String path;
  final IconData icon;
  final String title;
  final String? detail;
  final DevoteeSummary? devotee;
}

class _Search extends ConsumerStatefulWidget {
  const _Search();

  @override
  ConsumerState<_Search> createState() => _SearchState();
}

class _SearchState extends ConsumerState<_Search> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  int _request = 0;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Ctrl+K, or ⌘K on a Mac.
  bool _onKey(KeyEvent e) {
    final keys = HardwareKeyboard.instance;
    if (e is! KeyDownEvent ||
        e.logicalKey != LogicalKeyboardKey.keyK ||
        !(keys.isControlPressed || keys.isMetaPressed) ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    _focus.requestFocus();
    return true;
  }

  Future<Iterable<_Hit>> _find(TextEditingValue value) async {
    final request = ++_request;
    final text = value.text.trim();
    if (text.isEmpty) return const [];
    final l10n = AppLocalizations.of(context);
    final gu = languageOf(context) == 'gu';
    final permissions = ref.read(permissionsProvider);
    final wanted = text.toLowerCase();
    final pages = [
      for (final d in destinationsFor(permissions))
        if (d.path != '/menu')
          _Hit(path: d.path, icon: d.icon, title: d.label(l10n)),
      for (final t in menuToolsFor(permissions))
        _Hit(path: t.path, icon: t.icon, title: t.label(l10n)),
    ].where((p) => p.title.toLowerCase().contains(wanted)).take(4).toList();
    if (!permissions.has(Permission.devoteeRead)) return pages;

    // Wait for a pause in the typing before asking the server.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || request != _request) return const [];
    var people = const <DevoteeSummary>[];
    try {
      final page = await ref
          .read(devoteeRepositoryProvider)
          .find(DevoteeFilters(query: text), limit: 6);
      people = page.items;
    } on Object {
      // The pages and the full search still work.
    }
    return [
      for (final d in people)
        _Hit(
          path: '/devotees/${d.id}',
          icon: Icons.person_outline,
          title: localName(d.fullName, d.fullNameGu, gu ? 'gu' : 'en'),
          detail: [
            d.code,
            if (d.branchName != null)
              localName(d.branchName!, d.branchNameGu, gu ? 'gu' : 'en'),
          ].join(', '),
          devotee: d,
        ),
      ...pages,
      _Hit(
        path: Uri(path: '/devotees', queryParameters: {'q': text}).toString(),
        icon: Icons.search,
        title: l10n.topSearchAll(text),
      ),
    ];
  }

  Future<void> _open(_Hit hit) async {
    _text.clear();
    _focus.unfocus();
    if (await UnsavedGuard.mayLeave(context) && mounted) context.go(hit.path);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = AppColors.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) => RawAutocomplete<_Hit>(
        textEditingController: _text,
        focusNode: _focus,
        optionsBuilder: _find,
        // Keeps what was typed while a result is chosen.
        displayStringForOption: (_) => _text.text,
        onSelected: _open,
        fieldViewBuilder: (context, controller, focus, submit) => TextField(
          key: const Key('top-search'),
          controller: controller,
          focusNode: focus,
          onSubmitted: (_) => submit(),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            fillColor: c.page,
            hintText: l10n.topSearch,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: ExcludeSemantics(
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Ctrl K', style: theme.textTheme.labelSmall),
                ),
              ),
            ),
          ),
        ),
        optionsViewBuilder: (context, choose, options) {
          final lit = AutocompleteHighlightedOption.of(context);
          return Align(
            alignment: AlignmentDirectional.topStart,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Material(
                key: const Key('top-search-results'),
                elevation: 6,
                shadowColor: c.shadow.withValues(alpha: 0.4),
                color: c.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  side: BorderSide(color: c.hairlineStrong),
                ),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: box.maxWidth,
                    maxHeight: 460,
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(6),
                    children: [
                      for (final (i, o) in options.indexed)
                        ListTile(
                          key: Key('hit-${o.path}'),
                          dense: true,
                          minTileHeight: 48,
                          minVerticalPadding: 4,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.small,
                            ),
                          ),
                          selected: i == lit,
                          leading: o.devotee == null
                              ? SizedBox(
                                  width: 32,
                                  child: Icon(o.icon, size: 20),
                                )
                              : PersonAvatar(
                                  name: o.title,
                                  radius: 16,
                                  deceased: o.devotee!.isDeceased,
                                ),
                          title: Text(o.title),
                          subtitle: o.detail == null
                              ? null
                              : Text(
                                  o.detail!,
                                  style: theme.textTheme.labelSmall,
                                ),
                          onTap: () => choose(o),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The user's name and role; opens their account, the theme and sign-out.
class _Account extends ConsumerWidget {
  const _Account();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final profile = ref.watch(profileProvider).value;
    final email = ref.watch(authSnapshotProvider).value?.email;
    final name = profile?.displayName ?? email ?? '';
    final roles = [
      for (final r in profile?.roles ?? const <String>[]) roleName(l10n, r),
    ].join(', ');

    Future<void> go(String path) async {
      if (await UnsavedGuard.mayLeave(context) && context.mounted) {
        context.go(path);
      }
    }

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomEnd,
        padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        elevation: const WidgetStatePropertyAll(6),
        backgroundColor: WidgetStatePropertyAll(c.card),
      ),
      menuChildren: [
        SizedBox(
          width: 300,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(name, style: text.titleMedium),
                if (email != null && email != name)
                  Text(email, style: text.bodySmall),
                if (profile != null)
                  Text(
                    profile.globalScope
                        ? l10n.menuAllAreas
                        : profile.scopes.isEmpty
                        ? l10n.menuNoAreas
                        : l10n.menuYourAreas(profile.scopes.join('; ')),
                    style: text.bodySmall,
                  ),
                const SizedBox(height: 16),
                Text(l10n.themeTitle, style: text.labelMedium),
                const SizedBox(height: 6),
                const ThemePicker(),
              ],
            ),
          ),
        ),
        const Divider(),
        for (final (key, icon, label, onTap) in [
          (
            'account-password',
            Icons.lock_outline,
            l10n.passwordChange,
            () => go('/menu/change-password'),
          ),
          (
            'account-delete',
            Icons.no_accounts_outlined,
            l10n.delMenu,
            () => go('/menu/delete-account'),
          ),
          (
            'account-sign-out',
            Icons.logout,
            l10n.signOut,
            () => confirmSignOut(context, ref),
          ),
        ])
          MenuItemButton(
            key: Key(key),
            leadingIcon: Icon(icon, size: 20),
            onPressed: onTap,
            child: Text(label),
          ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: l10n.accountMenu,
        child: InkWell(
          key: const Key('account-menu'),
          borderRadius: BorderRadius.circular(AppRadius.control),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PersonAvatar(name: name, radius: 18),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                      if (roles.isNotEmpty)
                        Text(
                          roles,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more, size: 20, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
