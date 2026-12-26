import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_models.dart';
import '../../l10n/generated/app_localizations.dart';
import 'access_labels.dart';

/// Permission checkboxes grouped by module.
class PermissionPicker extends StatelessWidget {
  const PermissionPicker({
    required this.catalog,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final List<PermissionInfo> catalog;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final groups = groupByModule(catalog);
    return Column(
      children: [
        for (final entry in groups.entries)
          ExpansionTile(
            title: Text(permissionModuleName(l10n, entry.key)),
            subtitle: Text(
              l10n.rolePermissionsChosen(
                entry.value.where((p) => selected.contains(p.code)).length,
                entry.value.length,
              ),
            ),
            children: [
              for (final p in entry.value)
                CheckboxListTile(
                  key: Key('perm-${p.code}'),
                  value: selected.contains(p.code),
                  title: Text(permissionName(l10n, p.code, p.description)),
                  onChanged: enabled
                      ? (v) => onChanged(
                          v!
                              ? {...selected, p.code}
                              : ({...selected}..remove(p.code)),
                        )
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}
