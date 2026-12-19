import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'permission_picker.dart';
import '../../app/theme.dart';

class RolesScreen extends ConsumerWidget {
  const RolesScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateRoleDialog(),
    );
    if (code != null && context.mounted) {
      ref.invalidate(rolesProvider);
      context.go('/menu/roles/$code');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final roles = ref.watch(rolesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.rolesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('create-role'),
        onPressed: () => _create(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.roleCreate),
      ),
      body: AsyncView(
        value: roles,
        onRetry: () => ref.invalidate(rolesProvider),
        builder: (all) => ListView(
          children: [
            for (final r in all)
              ListTile(
                key: Key('role-${r.code}'),
                leading: Icon(
                  r.requiresMfa
                      ? Icons.admin_panel_settings
                      : Icons.badge_outlined,
                ),
                title: Text(r.name),
                subtitle: Text(
                  [
                    if (r.isSystem) l10n.roleSystem,
                    l10n.roleUsers(r.userCount),
                    l10n.rolePermissionCount(r.permissions.length),
                  ].join(', '),
                ),
                onTap: () => context.go('/menu/roles/${r.code}'),
              ),
          ],
        ),
      ),
    );
  }
}

class RoleDetailScreen extends ConsumerWidget {
  const RoleDetailScreen({required this.code, super.key});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final roles = ref.watch(rolesProvider);
    final catalog = ref.watch(permissionCatalogProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.rolesTitle)),
      body: AsyncView(
        value: roles,
        onRetry: () => ref.invalidate(rolesProvider),
        builder: (all) {
          final role = all.where((r) => r.code == code).firstOrNull;
          if (role == null) return const SizedBox.shrink();
          return AsyncView(
            value: catalog,
            onRetry: () => ref.invalidate(permissionCatalogProvider),
            builder: (perms) =>
                _RoleEditor(key: ValueKey(role), role: role, catalog: perms),
          );
        },
      ),
    );
  }
}

class _RoleEditor extends ConsumerStatefulWidget {
  const _RoleEditor({required this.role, required this.catalog, super.key});

  final RoleInfo role;
  final List<PermissionInfo> catalog;

  @override
  ConsumerState<_RoleEditor> createState() => _RoleEditorState();
}

class _RoleEditorState extends ConsumerState<_RoleEditor> {
  late final _name = TextEditingController(text: widget.role.name);
  late final _description = TextEditingController(
    text: widget.role.description ?? '',
  );
  late bool _requiresMfa = widget.role.requiresMfa;
  late Set<String> _permissions = {...widget.role.permissions};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final role = widget.role;
    final repo = ref.read(adminRepositoryProvider);
    setState(() => _busy = true);
    try {
      await repo.updateRole(
        code: role.code,
        name: _name.text.trim(),
        description: _description.text.trim(),
        requiresMfa: _requiresMfa,
      );
      if (!role.isLocked && !_sameSet(_permissions, role.permissions)) {
        await repo.setRolePermissions(role.code, _permissions);
      }
      ref.invalidate(rolesProvider);
      if (mounted) showMessage(context, l10n.saved);
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final role = widget.role;
    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${l10n.roleCode}: ${role.code}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            enabled: !role.isSystem,
            decoration: InputDecoration(labelText: l10n.roleName),
          ),
          TextField(
            controller: _description,
            decoration: InputDecoration(labelText: l10n.roleDescription),
          ),
          SwitchListTile(
            key: const Key('role-mfa'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.roleRequiresMfa),
            value: _requiresMfa,
            onChanged: role.isLocked
                ? null
                : (v) => setState(() => _requiresMfa = v),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.rolePermissions,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (role.isLocked)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(l10n.roleAdminLocked),
            ),
          PermissionPicker(
            catalog: widget.catalog,
            selected: _permissions,
            enabled: !role.isLocked,
            onChanged: (s) => setState(() => _permissions = s),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('role-save'),
            onPressed: _save,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}

bool _sameSet(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

/// Returns the new role's code on success.
class _CreateRoleDialog extends ConsumerStatefulWidget {
  const _CreateRoleDialog();

  @override
  ConsumerState<_CreateRoleDialog> createState() => _CreateRoleDialogState();
}

class _CreateRoleDialogState extends ConsumerState<_CreateRoleDialog> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _requiresMfa = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final code = _code.text.trim();
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(code)) {
      setState(() => _error = l10n.roleCodeHint);
      return;
    }
    if (_name.text.trim().isEmpty) {
      setState(() => _error = l10n.roleNameRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(adminRepositoryProvider)
          .createRole(
            code: code,
            name: _name.text.trim(),
            requiresMfa: _requiresMfa,
          );
      if (mounted) Navigator.pop(context, code);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.roleCreate),
      content: Column(
        spacing: AppSpace.field,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('role-code'),
            controller: _code,
            decoration: InputDecoration(
              labelText: l10n.roleCode,
              helperText: l10n.roleCodeHint,
            ),
          ),
          TextField(
            key: const Key('role-name'),
            controller: _name,
            decoration: InputDecoration(labelText: l10n.roleName),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.roleRequiresMfa),
            value: _requiresMfa,
            onChanged: (v) => setState(() => _requiresMfa = v),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('role-create-submit'),
          onPressed: _busy ? null : _submit,
          child: Text(l10n.roleCreate),
        ),
      ],
    );
  }
}
