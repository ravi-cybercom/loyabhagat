import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_models.dart';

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
    final groups = groupByModule(catalog);
    return Column(
      children: [
        for (final entry in groups.entries)
          ExpansionTile(
            title: Text(entry.key),
            subtitle: Text(
              '${entry.value.where((p) => selected.contains(p.code)).length}'
              ' / ${entry.value.length}',
            ),
            children: [
              for (final p in entry.value)
                CheckboxListTile(
                  key: Key('perm-${p.code}'),
                  dense: true,
                  value: selected.contains(p.code),
                  title: Text(p.code),
                  subtitle: p.description == null ? null : Text(p.description!),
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
