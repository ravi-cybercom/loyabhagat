import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/deletion/deletion_providers.dart';
import '../../core/requests/request_providers.dart';
import '../../l10n/generated/app_localizations.dart';

/// Menu tab: account, admin tools the user may use, and sign-out.
class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navMenu)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(profile?.displayName ?? email ?? ''),
            subtitle: Text(
              [
                if (email != null && profile?.displayName != null) email,
                if (profile != null && profile.roles.isNotEmpty)
                  profile.roles.join(', '),
              ].join('\n'),
            ),
            isThreeLine: email != null && (profile?.roles.isNotEmpty ?? false),
          ),
          if (profile != null)
            ListTile(
              key: const Key('menu-areas'),
              leading: const Icon(Icons.place_outlined),
              title: Text(
                profile.globalScope
                    ? l10n.menuAllAreas
                    : profile.scopes.isEmpty
                    ? l10n.menuNoAreas
                    : l10n.menuYourAreas(profile.scopes.join('; ')),
              ),
            ),
          const Divider(),
          if (permissions.has(Permission.registrationReview))
            ListTile(
              key: const Key('menu-registrations'),
              leading: const Icon(Icons.how_to_reg_outlined),
              title: Text(l10n.reviewRegistrationsTitle),
              trailing: (reviews?.registrations ?? 0) > 0
                  ? Badge(label: Text('${reviews!.registrations}'))
                  : null,
              onTap: () => context.go('/menu/registrations'),
            ),
          if (permissions.has(Permission.changeRequestReview))
            ListTile(
              key: const Key('menu-change-requests'),
              leading: const Icon(Icons.rate_review_outlined),
              title: Text(l10n.reviewChangesTitle),
              trailing: (reviews?.changes ?? 0) > 0
                  ? Badge(label: Text('${reviews!.changes}'))
                  : null,
              onTap: () => context.go('/menu/change-requests'),
            ),
          if (permissions.has(Permission.importRun))
            ListTile(
              key: const Key('menu-import'),
              leading: const Icon(Icons.upload_file),
              title: Text(l10n.impMenu),
              onTap: () => context.go('/menu/import'),
            ),
          if (permissions.has(Permission.userManage))
            ListTile(
              key: const Key('menu-users'),
              leading: const Icon(Icons.manage_accounts_outlined),
              title: Text(l10n.usersTitle),
              onTap: () => context.go('/menu/users'),
            ),
          if (permissions.has(Permission.roleManage))
            ListTile(
              key: const Key('menu-roles'),
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(l10n.rolesTitle),
              onTap: () => context.go('/menu/roles'),
            ),
          if (permissions.has(Permission.geographyManage))
            ListTile(
              key: const Key('menu-geography'),
              leading: const Icon(Icons.public),
              title: Text(l10n.geoTitle),
              onTap: () => context.go('/menu/geography'),
            ),
          if (permissions.has(Permission.branchManage))
            ListTile(
              key: const Key('menu-branches'),
              leading: const Icon(Icons.account_tree_outlined),
              title: Text(l10n.branchesTitle),
              onTap: () => context.go('/menu/branches'),
            ),
          if (permissions.hasAny([
            Permission.categoryRead,
            Permission.categoryManage,
          ]))
            ListTile(
              key: const Key('menu-categories'),
              leading: const Icon(Icons.label_outline),
              title: Text(l10n.categoriesTitle),
              onTap: () => context.go('/menu/categories'),
            ),
          if (permissions.has(Permission.santManage))
            ListTile(
              key: const Key('menu-sants'),
              leading: const Icon(Icons.self_improvement),
              title: Text(l10n.santsTitle),
              onTap: () => context.go('/menu/sants'),
            ),
          if (permissions.has(Permission.sevaManage))
            ListTile(
              key: const Key('menu-seva'),
              leading: const Icon(Icons.volunteer_activism_outlined),
              title: Text(l10n.sevaTypesTitle),
              onTap: () => context.go('/menu/seva'),
            ),
          if (permissions.has(Permission.relationshipTypeManage))
            ListTile(
              key: const Key('menu-relationships'),
              leading: const Icon(Icons.diversity_3_outlined),
              title: Text(l10n.relationshipTypesTitle),
              onTap: () => context.go('/menu/relationships'),
            ),
          if (permissions.has(Permission.auditRead))
            ListTile(
              key: const Key('menu-activity'),
              leading: const Icon(Icons.history),
              title: Text(l10n.auditTitle),
              onTap: () => context.go('/menu/activity'),
            ),
          if (permissions.has(Permission.settingsManage))
            ListTile(
              key: const Key('menu-settings'),
              leading: const Icon(Icons.settings_outlined),
              title: Text(l10n.setTitle),
              onTap: () => context.go('/menu/settings'),
            ),
          if (permissions.has(Permission.devoteeErase))
            ListTile(
              key: const Key('menu-deletions'),
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(l10n.delQueueTitle),
              trailing: (deletions ?? 0) > 0
                  ? Badge(label: Text('$deletions'))
                  : null,
              onTap: () => context.go('/menu/deletion-requests'),
            ),
          const Divider(),
          ListTile(
            key: const Key('menu-delete-account'),
            leading: const Icon(Icons.no_accounts_outlined),
            title: Text(l10n.delMenu),
            onTap: () => context.go('/menu/delete-account'),
          ),
          ListTile(
            key: const Key('menu-sign-out'),
            leading: const Icon(Icons.logout),
            title: Text(l10n.signOut),
            onTap: () => _signOut(context, ref),
          ),
        ],
      ),
    );
  }
}
