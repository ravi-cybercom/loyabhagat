import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart' show languageOf;
import '../../app/theme.dart';
import '../../shared/ui.dart';

/// Relationship types (ADM-06): the built-in ones (names only can change)
/// and ones an admin adds, each with its reverse for a man and a woman.
class RelationshipTypesScreen extends ConsumerWidget {
  const RelationshipTypesScreen({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    List<RelationshipType> all, [
    RelationshipType? type,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => RelationshipTypeDialog(all: all, type: type),
    );
    if (saved == true && context.mounted) {
      ref.invalidate(relationshipTypesProvider);
      showMessage(context, AppLocalizations.of(context).saved);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final types = ref.watch(relationshipTypesProvider(true));
    final all = types.value ?? const <RelationshipType>[];
    String name(String? id) =>
        all.where((t) => t.id == id).firstOrNull?.label(lang) ??
        l10n.relationshipTypeNone;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.relationshipTypesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('relationship-type-add'),
        onPressed: types.hasValue ? () => _open(context, ref, all) : null,
        icon: const Icon(Icons.add),
        label: Text(l10n.relationshipTypeAdd),
      ),
      body: AsyncView(
        value: types,
        onRetry: () => ref.invalidate(relationshipTypesProvider(true)),
        builder: (list) => ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [
            for (final t in list)
              ListTile(
                key: Key('relationship-type-${t.code}'),
                leading: const IconDisc(Icons.diversity_3_outlined),
                title: Text(t.label(lang)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in [
                      if (lang != 'gu' && t.labelGu != null) t.labelGu!,
                      if (t.inverseMaleId != null || t.inverseFemaleId != null)
                        l10n.relationshipTypeReverses(
                          name(t.inverseMaleId),
                          name(t.inverseFemaleId),
                        ),
                    ])
                      Text(line),
                    PillRow([
                      if (!t.isActive) StatusPill(l10n.relationshipTypeOff),
                    ]),
                  ],
                ),
                trailing: t.isSystem ? const Icon(Icons.lock_outline) : null,
                onTap: () => _open(context, ref, list, t),
              ),
          ],
        ),
      ),
    );
  }
}

/// Adds a relationship type or changes one. Pops with true when saved.
class RelationshipTypeDialog extends ConsumerStatefulWidget {
  const RelationshipTypeDialog({required this.all, this.type, super.key});

  final List<RelationshipType> all;
  final RelationshipType? type;

  @override
  ConsumerState<RelationshipTypeDialog> createState() =>
      _RelationshipTypeDialogState();
}

/// The id used in the reverse menus for "this same relationship", before a
/// new type has an id of its own.
const _self = '__self__';

class _RelationshipTypeDialogState
    extends ConsumerState<RelationshipTypeDialog> {
  late final _name = TextEditingController(text: widget.type?.labelEn);
  late final _nameGu = TextEditingController(text: widget.type?.labelGu);
  late String? _gender = widget.type?.fromGender;
  late String? _inverseMale = _start(widget.type?.inverseMaleId);
  late String? _inverseFemale = _start(widget.type?.inverseFemaleId);
  late bool _active = widget.type?.isActive ?? true;
  bool _busy = false;
  String? _error;

  bool get _locked => widget.type?.isSystem ?? false;

  String? _start(String? id) =>
      id != null && id == widget.type?.id ? _self : id;

  @override
  void dispose() {
    _name.dispose();
    _nameGu.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = l10n.relationshipNameRequired);
      return;
    }
    final nameGu = _nameGu.text.trim().isEmpty ? null : _nameGu.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(familyRepositoryProvider);
    try {
      final t = widget.type;
      if (t == null) {
        // A type that is its own reverse (cousin, say) gets its id first.
        final selfMale = _inverseMale == _self;
        final selfFemale = _inverseFemale == _self;
        final id = await repo.createRelationshipType(
          labelEn: name,
          labelGu: nameGu,
          fromGender: _gender,
          inverseMaleId: selfMale ? null : _inverseMale,
          inverseFemaleId: selfFemale ? null : _inverseFemale,
        );
        if (selfMale || selfFemale) {
          await repo.updateRelationshipType(
            id,
            labelEn: name,
            labelGu: nameGu,
            fromGender: _gender,
            inverseMaleId: selfMale ? id : _inverseMale,
            inverseFemaleId: selfFemale ? id : _inverseFemale,
            isActive: true,
          );
        }
      } else {
        String? real(String? v) => v == _self ? t.id : v;
        await repo.updateRelationshipType(
          t.id,
          labelEn: name,
          labelGu: nameGu,
          fromGender: _gender,
          inverseMaleId: real(_inverseMale),
          inverseFemaleId: real(_inverseFemale),
          isActive: _active,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<DropdownMenuItem<String?>> _reverseItems(String gender, String lang) {
    final l10n = AppLocalizations.of(context);
    final fitsSelf = _gender == null || _gender == gender;
    return [
      DropdownMenuItem(child: Text(l10n.relationshipTypeNone)),
      if (fitsSelf)
        DropdownMenuItem(value: _self, child: Text(l10n.relationshipTypeSame)),
      for (final t in widget.all)
        if (t.id != widget.type?.id &&
            (t.fromGender == null || t.fromGender == gender))
          DropdownMenuItem(value: t.id, child: Text(t.label(lang))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    return AlertDialog(
      title: Text(
        widget.type == null
            ? l10n.relationshipTypeAdd
            : l10n.relationshipTypeEdit,
      ),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_locked)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l10n.relationshipTypeBuiltIn),
              ),
            TextField(
              key: const Key('relationship-type-name'),
              controller: _name,
              decoration: InputDecoration(labelText: l10n.relationshipTypeName),
            ),
            TextField(
              key: const Key('relationship-type-name-gu'),
              controller: _nameGu,
              decoration: InputDecoration(
                labelText: l10n.relationshipTypeNameGu,
              ),
            ),
            DropdownButtonFormField<String?>(
              key: const Key('relationship-type-gender'),
              initialValue: _gender,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.relationshipTypeGender,
              ),
              items: [
                DropdownMenuItem(child: Text(l10n.relationshipTypeAnyone)),
                DropdownMenuItem(
                  value: 'male',
                  child: Text(l10n.relationshipTypeMen),
                ),
                DropdownMenuItem(
                  value: 'female',
                  child: Text(l10n.relationshipTypeWomen),
                ),
              ],
              onChanged: _locked ? null : (v) => setState(() => _gender = v),
            ),
            DropdownButtonFormField<String?>(
              key: const Key('relationship-type-inverse-male'),
              initialValue: _inverseMale,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.relationshipTypeInverseMale,
              ),
              items: _reverseItems('male', lang),
              onChanged: _locked
                  ? null
                  : (v) => setState(() => _inverseMale = v),
            ),
            DropdownButtonFormField<String?>(
              key: const Key('relationship-type-inverse-female'),
              initialValue: _inverseFemale,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.relationshipTypeInverseFemale,
              ),
              items: _reverseItems('female', lang),
              onChanged: _locked
                  ? null
                  : (v) => setState(() => _inverseFemale = v),
            ),
            if (widget.type != null && !_locked)
              SwitchListTile(
                key: const Key('relationship-type-active'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.relationshipTypeActive),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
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
          key: const Key('relationship-type-save'),
          onPressed: _busy ? null : _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
