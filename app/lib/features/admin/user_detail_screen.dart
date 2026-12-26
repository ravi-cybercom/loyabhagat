import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'permission_picker.dart';
import 'user_areas.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import 'access_labels.dart';
import '../../shared/layout.dart';

class UserDetailScreen extends ConsumerWidget {
  const UserDetailScreen({required this.userId, super.key});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final users = ref.watch(adminUsersProvider);
    return PageScaffold(
      title: l10n.usersTitle,
      body: AsyncView(
        value: users,
        onRetry: () => ref.invalidate(adminUsersProvider),
        builder: (all) {
          final user = all.where((u) => u.userId == userId).firstOrNull;
          if (user == null) {
            return EmptyState(
              icon: Icons.person_off_outlined,
              text: l10n.usersEmpty,
            );
          }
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

    return UnsavedGuard(
      unsaved: (rolesChanged || extraChanged) && !_busy,
      child: AbsorbPointer(
        absorbing: _busy,
        child: SectionColumns(
          // Being active, the roles and the areas; the long list of extra
          // permissions keeps the wide column.
          aside: const {0, 1, 3},
          header: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                PersonAvatar(name: user.label, radius: 28),
                const SizedBox(width: AppSpace.page),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.label,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final line in [user.email, user.phone])
                        if (line case final text? when text != user.label)
                          Text(text),
                    ],
                  ),
                ),
              ],
            ),
          ),
          children: [
            SectionCard(
              children: [
                SwitchListTile(
                  key: const Key('user-active'),
                  title: Text(l10n.userActive),
                  value: user.isActive,
                  onChanged: _toggleActive,
                ),
                ListTile(
                  leading: const Icon(Icons.phonelink_lock),
                  title: Text(l10n.userResetMfa),
                  subtitle: Text(l10n.userResetMfaBody),
                  onTap: _resetSecondFactor,
                ),
              ],
            ),
            SectionCard(
              title: l10n.userRoles,
              children: [
                ...switch (roles) {
                  AsyncValue(:final value?) => [
                    for (final r in value)
                      CheckboxListTile(
                        key: Key('role-${r.code}'),
                        value: _roles.contains(r.code),
                        title: Text(roleName(l10n, r.code, r.name)),
                        subtitle: r.requiresMfa
                            ? Text(l10n.roleRequiresMfa)
                            : null,
                        onChanged: (v) => setState(
                          () => v! ? _roles.add(r.code) : _roles.remove(r.code),
                        ),
                      ),
                  ],
                  AsyncValue(:final error?) => [
                    ErrorRow(
                      '$error',
                      onRetry: () => ref.invalidate(rolesProvider),
                    ),
                  ],
                  _ => [const LinearProgressIndicator()],
                },
                if (rolesChanged)
                  _SaveRow(
                    onPressed: () => _do(
                      () => repo.setUserRoles(
                        user.userId,
                        _roles.toList()..sort(),
                      ),
                      l10n.saved,
                    ),
                  ),
              ],
            ),
            SectionCard(
              title: l10n.userExtraPermissions,
              hint: l10n.userExtraPermissionsHint,
              children: [
                switch (catalog) {
                  AsyncValue(:final value?) => PermissionPicker(
                    catalog: value,
                    selected: _extra,
                    onChanged: (s) => setState(() => _extra = s),
                  ),
                  AsyncValue(:final error?) => ErrorRow(
                    '$error',
                    onRetry: () => ref.invalidate(permissionCatalogProvider),
                  ),
                  _ => const LinearProgressIndicator(),
                },
                if (extraChanged)
                  _SaveRow(
                    onPressed: () => _do(
                      () => repo.setUserPermissions(
                        user.userId,
                        _extra.toList()..sort(),
                      ),
                      l10n.saved,
                    ),
                  ),
              ],
            ),
            UserAreasSection(userId: user.userId),
          ],
        ),
      ),
    );
  }
}

bool _setEquals(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

class _SaveRow extends StatelessWidget {
  const _SaveRow({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Align(
      alignment: Alignment.centerRight,
      child: FilledButton(
        onPressed: onPressed,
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
        spacing: AppSpace.field,
        crossAxisAlignment: CrossAxisAlignment.start,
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
