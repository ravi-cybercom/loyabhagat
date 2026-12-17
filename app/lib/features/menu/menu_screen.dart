import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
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
          const Divider(),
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
