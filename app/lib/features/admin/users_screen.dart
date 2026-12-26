import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../../shared/ui.dart';
import 'access_labels.dart';
import '../../shared/layout.dart';

class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => const InviteUserDialog(),
    );
    if (email != null && mounted) {
      ref.invalidate(adminUsersProvider);
      showMessage(context, AppLocalizations.of(context).inviteDone(email));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final users = ref.watch(adminUsersProvider);

    return PageScaffold(
      title: l10n.usersTitle,
      action: PageAction(
        key: const Key('invite'),
        onPressed: _invite,
        icon: Icons.person_add_alt,
        label: l10n.inviteTitle,
      ),
      body: AsyncView(
        value: users,
        onRetry: () => ref.invalidate(adminUsersProvider),
        builder: (all) {
          final shown = all.where((u) => u.matches(_query)).toList();
          if (isWide(context)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width: 480,
                      child: SearchField(
                        controller: _search,
                        hint: l10n.usersSearch,
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: shown.isEmpty
                      ? EmptyState(
                          icon: Icons.search_off,
                          text: all.isEmpty
                              ? l10n.usersEmpty
                              : l10n.usersNoMatch,
                        )
                      : TileList(
                          minTileWidth: 340,
                          children: [for (final u in shown) _UserTile(user: u)],
                        ),
                ),
              ],
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(adminUsersProvider.future),
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: shown.isEmpty ? 2 : shown.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: SearchField(
                      controller: _search,
                      hint: l10n.usersSearch,
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  );
                }
                if (shown.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: EmptyState(
                      icon: Icons.search_off,
                      text: all.isEmpty ? l10n.usersEmpty : l10n.usersNoMatch,
                    ),
                  );
                }
                return _UserTile(user: shown[i - 1]);
              },
            ),
          );
        },
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lastLogin = user.lastLoginAt;
    final details = [
      if (user.email != null && user.displayName != null) user.email!,
      lastLogin == null
          ? l10n.userNeverSignedIn
          : l10n.userLastLogin(
              dateFormatOf(context).add_jm().format(lastLogin),
            ),
    ];
    return ListTile(
      leading: PersonAvatar(name: user.label),
      title: Text(user.label),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in details) Text(line),
          PillRow([
            if (!user.isActive)
              StatusPill(l10n.userInactive, tone: PillTone.error),
            if (user.roles.isEmpty)
              StatusPill(l10n.userNoRoles, tone: PillTone.warning),
            for (final r in user.roles)
              StatusPill(roleName(l10n, r), tone: PillTone.accent),
          ]),
        ],
      ),
      onTap: () => context.go('/menu/users/${user.userId}'),
    );
  }
}

/// Creates a sign-in account. Returns the email on success.
class InviteUserDialog extends ConsumerStatefulWidget {
  const InviteUserDialog({super.key});

  @override
  ConsumerState<InviteUserDialog> createState() => _InviteUserDialogState();
}

class _InviteUserDialogState extends ConsumerState<InviteUserDialog> {
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _roles = <String>{};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final email = _email.text.trim().toLowerCase();
    if (!isValidEmail(email)) {
      setState(() => _error = l10n.errorInvalidEmail);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(adminRepositoryProvider)
          .inviteUser(
            email: email,
            displayName: _name.text.trim().isEmpty ? null : _name.text.trim(),
            roles: _roles.toList()..sort(),
          );
      if (mounted) Navigator.pop(context, email);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final roles = ref.watch(rolesProvider);

    return AlertDialog(
      title: Text(l10n.inviteTitle),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('invite-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: l10n.signInEmailLabel),
            ),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.inviteName),
            ),
            Text(l10n.userRoles, style: Theme.of(context).textTheme.labelLarge),
            ...switch (roles) {
              AsyncValue(:final value?) => [
                for (final r in value)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _roles.contains(r.code),
                    title: Text(roleName(l10n, r.code, r.name)),
                    onChanged: (v) => setState(
                      () => v! ? _roles.add(r.code) : _roles.remove(r.code),
                    ),
                  ),
              ],
              AsyncValue(:final error?) => [Text('$error')],
              _ => [const LinearProgressIndicator()],
            },
            if (_error != null) FormError(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('invite-submit'),
          onPressed: _busy ? null : _submit,
          child: Text(l10n.inviteSubmit),
        ),
      ],
    );
  }
}
