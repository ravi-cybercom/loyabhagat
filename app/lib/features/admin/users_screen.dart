import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';

class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  String _query = '';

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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.usersTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('invite'),
        onPressed: _invite,
        icon: const Icon(Icons.person_add_alt),
        label: Text(l10n.inviteTitle),
      ),
      body: AsyncView(
        value: users,
        onRetry: () => ref.invalidate(adminUsersProvider),
        builder: (all) {
          final shown = all.where((u) => u.matches(_query)).toList();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(adminUsersProvider.future),
            child: ListView.builder(
              itemCount: shown.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: l10n.usersSearch,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => _query = v),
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
      user.roles.isEmpty ? l10n.userNoRoles : user.roles.join(', '),
      lastLogin == null
          ? l10n.userNeverSignedIn
          : l10n.userLastLogin(DateFormat.yMMMd().add_jm().format(lastLogin)),
    ];
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.of(context).raised,
        foregroundColor: AppColors.of(context).text2,
        child: Icon(user.isActive ? Icons.person : Icons.person_off),
      ),
      title: Text(user.label),
      subtitle: Text(details.join('\n')),
      isThreeLine: details.length > 2,
      trailing: user.isActive ? null : Chip(label: Text(l10n.userInactive)),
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
            const SizedBox(height: 16),
            Text(l10n.userRoles, style: Theme.of(context).textTheme.labelLarge),
            ...switch (roles) {
              AsyncValue(:final value?) => [
                for (final r in value)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _roles.contains(r.code),
                    title: Text(r.name),
                    onChanged: (v) => setState(
                      () => v! ? _roles.add(r.code) : _roles.remove(r.code),
                    ),
                  ),
              ],
              AsyncValue(:final error?) => [Text('$error')],
              _ => [const LinearProgressIndicator()],
            },
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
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
