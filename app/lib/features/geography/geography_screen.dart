import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geo/geo_models.dart';
import '../../core/geo/geo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'geo_widgets.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';

/// Geography manager (ADM-02): browse the tree one level at a time; add,
/// rename, move and turn places off or on. Places are never deleted.
class GeographyScreen extends ConsumerWidget {
  const GeographyScreen({this.parentId, super.key});

  /// Null shows the countries.
  final String? parentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final id = parentId;
    final crumbs = id == null
        ? const AsyncValue<List<GeoCrumb>>.data([])
        : ref.watch(geoAncestorsProvider(id));
    final children = ref.watch(geoChildrenProvider(id));
    final parent = crumbs.value?.lastOrNull;
    final childLevels = parent == null
        ? (id == null ? const [GeoLevel.country] : const <GeoLevel>[])
        : parent.level.childLevels;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          parent == null
              ? l10n.geoTitle
              : localName(parent.name, parent.nameGu, lang),
        ),
      ),
      floatingActionButton: childLevels.isEmpty
          ? null
          : FloatingActionButton.extended(
              key: const Key('geo-add'),
              icon: const Icon(Icons.add),
              label: Text(l10n.geoAdd),
              onPressed: () => _add(context, ref, childLevels),
            ),
      body: Column(
        children: [
          if (id != null) _Breadcrumbs(crumbs: crumbs.value ?? const []),
          Expanded(
            child: AsyncView(
              value: children,
              onRetry: () => ref.invalidate(geoChildrenProvider(id)),
              builder: (units) => units.isEmpty
                  ? EmptyState(icon: Icons.public, text: l10n.geoEmpty)
                  : ListView(
                      padding: const EdgeInsets.only(top: 8, bottom: 96),
                      children: [
                        for (final u in units) _UnitTile(unit: u, parentId: id),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    List<GeoLevel> levels,
  ) async {
    final l10n = AppLocalizations.of(context);
    final result = await showDialog<PlaceForm>(
      context: context,
      builder: (_) => PlaceDialog(title: l10n.geoAdd, levels: levels),
    );
    if (result == null || !context.mounted) return;
    await runAndReport(context, () async {
      await ref
          .read(geoRepositoryProvider)
          .createUnit(
            parentId: parentId,
            level: result.level,
            name: result.name,
            nameGu: result.nameGu,
            postalCodes: result.postalCodes,
          );
      ref.invalidate(geoChildrenProvider(parentId));
    }, l10n.saved);
  }
}

/// Runs [action] and shows [done] or the error in a snack bar.
Future<void> runAndReport(
  BuildContext context,
  Future<void> Function() action,
  String done,
) async {
  try {
    await action();
    if (context.mounted) showMessage(context, done);
  } catch (e) {
    if (context.mounted) showMessage(context, '$e');
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.crumbs});

  final List<GeoCrumb> crumbs;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          TextButton(
            onPressed: () => context.go('/menu/geography'),
            child: Text(l10n.geoTitle),
          ),
          for (final c in crumbs) ...[
            const Icon(Icons.chevron_right, size: 18),
            TextButton(
              onPressed: c == crumbs.last
                  ? null
                  : () => context.go('/menu/geography/${c.id}'),
              child: Text(localName(c.name, c.nameGu, lang)),
            ),
          ],
        ],
      ),
    );
  }
}

enum _UnitAction { edit, move, toggle }

class _UnitTile extends ConsumerWidget {
  const _UnitTile({required this.unit, required this.parentId});

  final GeoUnit unit;
  final String? parentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final details = [
      levelLabel(l10n, unit.level),
      if (unit.postalCodes.isNotEmpty) unit.postalCodes.join(', '),
    ].join(', ');
    return ListTile(
      key: Key('geo-${unit.id}'),
      title: Text(
        localName(unit.name, unit.nameGu, lang),
        style: unit.isActive
            ? null
            : TextStyle(color: AppColors.of(context).muted),
      ),
      leading: IconDisc(switch (unit.level) {
        GeoLevel.country => Icons.public,
        GeoLevel.state => Icons.map_outlined,
        GeoLevel.district => Icons.terrain_outlined,
        GeoLevel.city => Icons.location_city_outlined,
        GeoLevel.area => Icons.place_outlined,
      }),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details),
          PillRow([if (!unit.isActive) StatusPill(l10n.userInactive)]),
        ],
      ),
      onTap: unit.level == GeoLevel.area
          ? null
          : () => context.go('/menu/geography/${unit.id}'),
      trailing: PopupMenuButton<_UnitAction>(
        key: Key('geo-menu-${unit.id}'),
        onSelected: (a) => _act(context, ref, a),
        itemBuilder: (_) => [
          PopupMenuItem(value: _UnitAction.edit, child: Text(l10n.edit)),
          if (unit.level != GeoLevel.country)
            PopupMenuItem(value: _UnitAction.move, child: Text(l10n.geoMove)),
          PopupMenuItem(
            value: _UnitAction.toggle,
            child: Text(unit.isActive ? l10n.geoTurnOff : l10n.geoTurnOn),
          ),
        ],
      ),
    );
  }

  Future<void> _act(BuildContext context, WidgetRef ref, _UnitAction a) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(geoRepositoryProvider);
    switch (a) {
      case _UnitAction.edit:
        final form = await showDialog<PlaceForm>(
          context: context,
          builder: (_) => PlaceDialog(title: l10n.edit, initial: unit),
        );
        if (form == null || !context.mounted) return;
        await runAndReport(context, () async {
          await repo.updateUnit(
            id: unit.id,
            name: form.name,
            nameGu: form.nameGu,
            postalCodes: form.postalCodes,
            isActive: unit.isActive,
          );
          ref
            ..invalidate(geoChildrenProvider(parentId))
            ..invalidate(geoAncestorsProvider);
        }, l10n.saved);
      case _UnitAction.move:
        final target = await showGeoPicker(
          context,
          title: l10n.geoMoveTitle,
          excludeId: unit.id,
        );
        if (target == null || !context.mounted) return;
        await runAndReport(context, () async {
          await repo.moveUnit(unit.id, target.id);
          ref
            ..invalidate(geoChildrenProvider)
            ..invalidate(geoAncestorsProvider);
        }, l10n.saved);
      case _UnitAction.toggle:
        await runAndReport(context, () async {
          await repo.updateUnit(
            id: unit.id,
            name: unit.name,
            nameGu: unit.nameGu,
            postalCodes: unit.postalCodes,
            isActive: !unit.isActive,
          );
          ref.invalidate(geoChildrenProvider(parentId));
        }, l10n.saved);
    }
  }
}

/// What the add or edit dialog returns.
typedef PlaceForm = ({
  GeoLevel level,
  String name,
  String? nameGu,
  List<String> postalCodes,
});

/// Add a place (with [levels] to choose from) or edit [initial].
class PlaceDialog extends StatefulWidget {
  const PlaceDialog({
    required this.title,
    this.levels = const [],
    this.initial,
    super.key,
  });

  final String title;
  final List<GeoLevel> levels;
  final GeoUnit? initial;

  @override
  State<PlaceDialog> createState() => _PlaceDialogState();
}

class _PlaceDialogState extends State<PlaceDialog> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _nameGu = TextEditingController(text: widget.initial?.nameGu);
  late final _pins = TextEditingController(
    text: widget.initial?.postalCodes.join(', '),
  );
  late GeoLevel _level = widget.initial?.level ?? widget.levels.first;
  bool _showError = false;

  @override
  void dispose() {
    _name.dispose();
    _nameGu.dispose();
    _pins.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _showError = true);
      return;
    }
    final gu = _nameGu.text.trim();
    Navigator.pop<PlaceForm>(context, (
      level: _level,
      name: _name.text.trim(),
      nameGu: gu.isEmpty ? null : gu,
      postalCodes: parsePostalCodes(_pins.text),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.initial == null && widget.levels.length > 1)
              DropdownButtonFormField<GeoLevel>(
                key: const Key('place-level'),
                initialValue: _level,
                decoration: InputDecoration(labelText: l10n.geoLevel),
                items: [
                  for (final l in widget.levels)
                    DropdownMenuItem(
                      value: l,
                      child: Text(levelLabel(l10n, l)),
                    ),
                ],
                onChanged: (l) => setState(() => _level = l!),
              ),
            TextField(
              key: const Key('place-name'),
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.geoName,
                errorText: _showError && _name.text.trim().isEmpty
                    ? l10n.geoNameRequired
                    : null,
              ),
            ),
            TextField(
              key: const Key('place-name-gu'),
              controller: _nameGu,
              decoration: InputDecoration(labelText: l10n.geoNameGu),
            ),
            TextField(
              key: const Key('place-pins'),
              controller: _pins,
              decoration: InputDecoration(labelText: l10n.geoPostalCodes),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('place-submit'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
