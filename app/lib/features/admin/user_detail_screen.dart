import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'permission_picker.dart';
import 'user_areas.dart';

class UserDetailScreen extends ConsumerWidget {
  const UserDetailScreen({required this.userId, super.key});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final users = ref.watch(adminUsersProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.usersTitle)),
      body: AsyncView(
        value: users,
        onRetry: () => ref.invalidate(adminUsersProvider),
        builder: (all) {
          final user = all.where((u) => u.userId == userId).firstOrNull;
          if (user == null) return Center(child: Text(l10n.usersEmpty));
          return _UserEditor(key: ValueKey(user), user: user);
        },
      ),
    );
  }
}

class _UserEditor extends ConsumerStatefulWidget {
  const _UserEditor({required this.user, super.key});

  final AdminUser user;

  @override
  ConsumerState<_UserEditor> createState() => _UserEditorState();
}

class _UserEditorState extends ConsumerState<_UserEditor> {
  late final Set<String> _roles = widget.user.roles.toSet();
  late Set<String> _extra = widget.user.extraPermissions.toSet();
  bool _busy = false;

  Future<void> _do(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(adminUsersProvider);
      if (mounted) showMessage(context, done);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleActive(bool active) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(adminRepositoryProvider);
    if (active) {
      await _do(
        () => repo.setUserActive(widget.user.userId, active: true),
        l10n.saved,
      );
      return;
    }
    final result = await showDialog<({String reason})>(
      context: context,
      builder: (_) => const _DisableDialog(),
    );
    if (result != null) {
      await _do(
        () => repo.setUserActive(
          widget.user.userId,
          active: false,
          reason: result.reason.isEmpty ? null : result.reason,
        ),
        l10n.saved,
      );
    }
  }

  Future<void> _resetSecondFactor() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.userResetMfa),
        content: Text(l10n.userResetMfaBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.reset),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      await _do(
        () => ref
            .read(adminRepositoryProvider)
            .resetSecondFactor(widget.user.userId),
        l10n.userMfaReset,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = widget.user;
    final roles = ref.watch(rolesProvider);
    final catalog = ref.watch(permissionCatalogProvider);
    final repo = ref.read(adminRepositoryProvider);
    final rolesChanged = !_setEquals(_roles, user.roles.toSet());
    final extraChanged = !_setEquals(_extra, user.extraPermissions.toSet());

    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          ListTile(
            title: Text(
              user.label,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            subtitle: Text(
              [user.email, user.phone].whereType<String>().join('\n'),
            ),
          ),
          SwitchListTile(
            key: const Key('user-active'),
            title: Text(l10n.userActive),
            value: user.isActive,
            onChanged: _toggleActive,
          ),
          const Divider(),
          _Header(l10n.userRoles),
          ...switch (roles) {
            AsyncValue(:final value?) => [
              for (final r in value)
                CheckboxListTile(
                  key: Key('role-${r.code}'),
                  value: _roles.contains(r.code),
                  title: Text(r.name),
                  subtitle: r.requiresMfa ? Text(l10n.roleRequiresMfa) : null,
                  onChanged: (v) => setState(
                    () => v! ? _roles.add(r.code) : _roles.remove(r.code),
                  ),
                ),
            ],
            AsyncValue(:final error?) => [ListTile(title: Text('$error'))],
            _ => [const LinearProgressIndicator()],
          },
          _SaveRow(
            enabled: rolesChanged,
            onPressed: () => _do(
              () => repo.setUserRoles(user.userId, _roles.toList()..sort()),
              l10n.saved,
            ),
          ),
          const Divider(),
          _Header(l10n.userExtraPermissions),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l10n.userExtraPermissionsHint),
          ),
          ...switch (catalog) {
            AsyncValue(:final value?) => [
              PermissionPicker(
                catalog: value,
                selected: _extra,
                onChanged: (s) => setState(() => _extra = s),
              ),
            ],
            AsyncValue(:final error?) => [ListTile(title: Text('$error'))],
            _ => [const LinearProgressIndicator()],
          },
          _SaveRow(
            enabled: extraChanged,
            onPressed: () => _do(
              () =>
                  repo.setUserPermissions(user.userId, _extra.toList()..sort()),
              l10n.saved,
            ),
          ),
          const Divider(),
          _Header(l10n.userAreas),
          UserAreasSection(userId: user.userId),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.phonelink_lock),
            title: Text(l10n.userResetMfa),
            subtitle: Text(l10n.userResetMfaBody),
            onTap: _resetSecondFactor,
          ),
        ],
      ),
    );
  }
}

bool _setEquals(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _SaveRow extends StatelessWidget {
  const _SaveRow({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Align(
      alignment: Alignment.centerRight,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        child: Text(AppLocalizations.of(context).save),
      ),
    ),
  );
}

/// Asks for confirmation and an optional reason. Returns null on cancel.
class _DisableDialog extends StatefulWidget {
  const _DisableDialog();

  @override
  State<_DisableDialog> createState() => _DisableDialogState();
}

class _DisableDialogState extends State<_DisableDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.userDisableTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.userDisableBody),
          TextField(
            key: const Key('disable-reason'),
            controller: _reason,
            decoration: InputDecoration(labelText: l10n.userDisableReason),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, (reason: _reason.text.trim())),
          child: Text(l10n.disable),
        ),
      ],
    );
  }
}
