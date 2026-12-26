import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/deletion/deletion_providers.dart';
import '../../core/requests/request_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../shared/theme_switch.dart';
import '../admin/access_labels.dart';
import '../../shared/layout.dart';

/// Asks, then signs out.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.signOutConfirm),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.signOut),
        ),
      ],
    ),
  );
  if (ok ?? false) await ref.read(authRepositoryProvider).signOut();
}

/// Menu tab: account, admin tools the user may use, and sign-out.
class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(profileProvider).value;
    final email = ref.watch(authSnapshotProvider).value?.email;
    final permissions = ref.watch(permissionsProvider);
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

    final name = profile?.displayName ?? email ?? '';
    final groups = <(String, List<Widget>)>[
      (
        l10n.menuGroupReview,
        [
          if (permissions.has(Permission.registrationReview))
            _Entry(
              key: const Key('menu-registrations'),
              icon: Icons.how_to_reg_outlined,
              title: l10n.reviewRegistrationsTitle,
              count: reviews?.registrations,
              onTap: () => context.go('/menu/registrations'),
            ),
          if (permissions.has(Permission.changeRequestReview))
            _Entry(
              key: const Key('menu-change-requests'),
              icon: Icons.rate_review_outlined,
              title: l10n.reviewChangesTitle,
              count: reviews?.changes,
              onTap: () => context.go('/menu/change-requests'),
            ),
          if (permissions.has(Permission.devoteeErase))
            _Entry(
              key: const Key('menu-deletions'),
              icon: Icons.person_remove_outlined,
              title: l10n.delQueueTitle,
              count: deletions,
              onTap: () => context.go('/menu/deletion-requests'),
            ),
        ],
      ),
      (
        l10n.menuGroupLists,
        [
          if (permissions.has(Permission.branchManage))
            _Entry(
              key: const Key('menu-branches'),
              icon: Icons.account_tree_outlined,
              title: l10n.branchesTitle,
              onTap: () => context.go('/menu/branches'),
            ),
          if (permissions.has(Permission.geographyManage))
            _Entry(
              key: const Key('menu-geography'),
              icon: Icons.public,
              title: l10n.geoTitle,
              onTap: () => context.go('/menu/geography'),
            ),
          if (permissions.hasAny([
            Permission.categoryRead,
            Permission.categoryManage,
          ]))
            _Entry(
              key: const Key('menu-categories'),
              icon: Icons.label_outline,
              title: l10n.categoriesTitle,
              onTap: () => context.go('/menu/categories'),
            ),
          if (permissions.has(Permission.santManage))
            _Entry(
              key: const Key('menu-sants'),
              icon: Icons.self_improvement,
              title: l10n.santsTitle,
              onTap: () => context.go('/menu/sants'),
            ),
          if (permissions.has(Permission.sevaManage))
            _Entry(
              key: const Key('menu-seva'),
              icon: Icons.volunteer_activism_outlined,
              title: l10n.sevaTypesTitle,
              onTap: () => context.go('/menu/seva'),
            ),
          if (permissions.has(Permission.relationshipTypeManage))
            _Entry(
              key: const Key('menu-relationships'),
              icon: Icons.diversity_3_outlined,
              title: l10n.relationshipTypesTitle,
              onTap: () => context.go('/menu/relationships'),
            ),
        ],
      ),
      (
        l10n.menuGroupAdmin,
        [
          if (permissions.has(Permission.importRun))
            _Entry(
              key: const Key('menu-import'),
              icon: Icons.upload_file,
              title: l10n.impMenu,
              onTap: () => context.go('/menu/import'),
            ),
          if (permissions.has(Permission.userManage))
            _Entry(
              key: const Key('menu-users'),
              icon: Icons.manage_accounts_outlined,
              title: l10n.usersTitle,
              onTap: () => context.go('/menu/users'),
            ),
          if (permissions.has(Permission.roleManage))
            _Entry(
              key: const Key('menu-roles'),
              icon: Icons.admin_panel_settings_outlined,
              title: l10n.rolesTitle,
              onTap: () => context.go('/menu/roles'),
            ),
          if (permissions.has(Permission.auditRead))
            _Entry(
              key: const Key('menu-activity'),
              icon: Icons.history,
              title: l10n.auditTitle,
              onTap: () => context.go('/menu/activity'),
            ),
          if (permissions.has(Permission.settingsManage))
            _Entry(
              key: const Key('menu-settings'),
              icon: Icons.settings_outlined,
              title: l10n.setTitle,
              onTap: () => context.go('/menu/settings'),
            ),
        ],
      ),
      (
        l10n.menuGroupAccount,
        [
          _Entry(
            key: const Key('menu-change-password'),
            icon: Icons.lock_outline,
            title: l10n.passwordChange,
            onTap: () => context.go('/menu/change-password'),
          ),
          _Entry(
            key: const Key('menu-delete-account'),
            icon: Icons.no_accounts_outlined,
            title: l10n.delMenu,
            onTap: () => context.go('/menu/delete-account'),
          ),
          _Entry(
            key: const Key('menu-sign-out'),
            icon: Icons.logout,
            title: l10n.signOut,
            onTap: () => confirmSignOut(context, ref),
          ),
        ],
      ),
    ];

    return PageScaffold(
      title: l10n.navMenu,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          SectionCard(
            padding: const EdgeInsets.all(AppSpace.page),
            dividers: false,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonAvatar(name: name, radius: 28),
                  const SizedBox(width: AppSpace.page),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (email != null && profile?.displayName != null)
                          Text(
                            email,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        PillRow([
                          for (final r in profile?.roles ?? const <String>[])
                            StatusPill(
                              roleName(l10n, r),
                              tone: PillTone.accent,
                            ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
              if (profile != null) ...[
                const SizedBox(height: AppSpace.md),
                Row(
                  key: const Key('menu-areas'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.place_outlined, size: 20),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        profile.globalScope
                            ? l10n.menuAllAreas
                            : profile.scopes.isEmpty
                            ? l10n.menuNoAreas
                            : l10n.menuYourAreas(profile.scopes.join('; ')),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          SectionCard(
            title: l10n.themeTitle,
            padding: const EdgeInsets.all(AppSpace.page),
            children: const [ThemePicker()],
          ),
          for (final (title, entries) in groups)
            if (entries.isNotEmpty)
              SectionCard(title: title, children: entries),
        ],
      ),
    );
  }
}

/// One line of the menu: what it opens, and how many things wait there.
class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.onTap,
    this.count,
    super.key,
  });

  final IconData icon;
  final String title;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: AppColors.of(context).accent),
    title: Text(title),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if ((count ?? 0) > 0) Badge(label: Text('$count')),
        const SizedBox(width: AppSpace.xs),
        const Icon(Icons.chevron_right),
      ],
    ),
    onTap: onTap,
  );
}
