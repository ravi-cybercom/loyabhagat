import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_models.dart';
import '../../core/admin/admin_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'permission_picker.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import 'access_labels.dart';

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
        builder: (all) => RefreshIndicator(
          onRefresh: () => ref.refresh(rolesProvider.future),
          child: ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 96),
            children: [
              for (final r in all)
                ListTile(
                  key: Key('role-${r.code}'),
                  leading: IconDisc(
                    r.requiresMfa
                        ? Icons.admin_panel_settings_outlined
                        : Icons.badge_outlined,
                  ),
                  title: Text(roleName(l10n, r.code, r.name)),
                  subtitle: Text(
                    [
                      l10n.roleUsers(r.userCount),
                      l10n.rolePermissionCount(r.permissions.length),
                    ].join(', '),
                  ),
                  trailing: r.isSystem ? StatusPill(l10n.roleSystem) : null,
                  onTap: () => context.go('/menu/roles/${r.code}'),
                ),
            ],
          ),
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
    final name = roles.value?.where((r) => r.code == code).firstOrNull?.name;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          name == null ? l10n.rolesTitle : roleName(l10n, code, name),
        ),
      ),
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

  bool get _changed {
    final r = widget.role;
    return _name.text.trim() != r.name ||
        _description.text.trim() != (r.description ?? '') ||
        _requiresMfa != r.requiresMfa ||
        !_sameSet(_permissions, r.permissions);
  }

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
    return UnsavedGuard(
      unsaved: _changed && !_busy,
      child: Column(
        children: [
          Expanded(
            child: AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpace.field,
                      children: [
                        TextField(
                          key: const Key('role-edit-name'),
                          controller: _name,
                          enabled: !role.isSystem,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.roleName,
                            helperText: '${l10n.roleCode}: ${role.code}',
                            errorText: _name.text.trim().isEmpty
                                ? l10n.roleNameRequired
                                : null,
                          ),
                        ),
                        TextField(
                          controller: _description,
                          onChanged: (_) => setState(() {}),
                          minLines: 1,
                          maxLines: 3,
                          decoration: InputDecoration(
                            labelText: l10n.roleDescription,
                          ),
                        ),
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile(
                            key: const Key('role-mfa'),
                            title: Text(l10n.roleRequiresMfa),
                            value: _requiresMfa,
                            onChanged: role.isLocked
                                ? null
                                : (v) => setState(() => _requiresMfa = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: l10n.rolePermissions,
                    hint: role.isLocked ? l10n.roleAdminLocked : null,
                    children: [
                      PermissionPicker(
                        catalog: widget.catalog,
                        selected: _permissions,
                        enabled: !role.isLocked,
                        onChanged: (s) => setState(() => _permissions = s),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          FormActionBar(
            buttonKey: const Key('role-save'),
            label: l10n.save,
            busy: _busy,
            onPressed: _changed && _name.text.trim().isNotEmpty ? _save : null,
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
      content: SingleChildScrollView(
        child: Column(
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
          key: const Key('role-create-submit'),
          onPressed: _busy ? null : _submit,
          child: Text(l10n.roleCreate),
        ),
      ],
    );
  }
}
