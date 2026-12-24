import 'package:material_ui/material_ui.dart';

import '../../core/geo/geo_models.dart' show localName;
import '../../core/lookups/lookups_models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'lookup_labels.dart';
import '../../app/theme.dart';

/// What the name dialog returns.
typedef NameForm = ({String name, String? nameGu});

/// Name in English and Gujarati, for a category or a seva type.
class NameDialog extends StatefulWidget {
  const NameDialog({required this.title, this.name, this.nameGu, super.key});

  final String title;
  final String? name;
  final String? nameGu;

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _nameGu = TextEditingController(text: widget.nameGu);
  bool _showErrors = false;

  @override
  void dispose() {
    _name.dispose();
    _nameGu.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    final gu = _nameGu.text.trim();
    Navigator.pop<NameForm>(context, (
      name: _name.text.trim(),
      nameGu: gu.isEmpty ? null : gu,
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
            TextField(
              key: const Key('lookup-name'),
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.geoName,
                errorText: _showErrors && _name.text.trim().isEmpty
                    ? l10n.geoNameRequired
                    : null,
              ),
            ),
            TextField(
              key: const Key('lookup-name-gu'),
              controller: _nameGu,
              decoration: InputDecoration(labelText: l10n.geoNameGu),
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
          key: const Key('lookup-submit'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// What the Sant dialog returns.
typedef SantForm = ({
  String? title,
  String name,
  String? nameGu,
  String? notes,
});

class SantDialog extends StatefulWidget {
  const SantDialog({required this.heading, this.initial, super.key});

  final String heading;
  final Sant? initial;

  @override
  State<SantDialog> createState() => _SantDialogState();
}

class _SantDialogState extends State<SantDialog> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _nameGu = TextEditingController(text: widget.initial?.nameGu);
  late final _notes = TextEditingController(text: widget.initial?.notes);
  bool _showErrors = false;

  @override
  void dispose() {
    _title.dispose();
    _name.dispose();
    _nameGu.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    Navigator.pop<SantForm>(context, (
      title: _opt(_title),
      name: _name.text.trim(),
      nameGu: _opt(_nameGu),
      notes: _opt(_notes),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.heading),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('sant-title'),
              controller: _title,
              decoration: InputDecoration(
                labelText: l10n.santTitleField,
                helperText: l10n.santTitleHint,
              ),
            ),
            TextField(
              key: const Key('sant-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: l10n.geoName,
                errorText: _showErrors && _name.text.trim().isEmpty
                    ? l10n.geoNameRequired
                    : null,
              ),
            ),
            TextField(
              key: const Key('sant-name-gu'),
              controller: _nameGu,
              decoration: InputDecoration(labelText: l10n.geoNameGu),
            ),
            TextField(
              key: const Key('sant-notes'),
              controller: _notes,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.santNotes),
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
          key: const Key('sant-submit'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// What the category dialog returns. A null [categoryId] takes the category
/// off.
typedef CategoryChoice = ({String? categoryId, String reason});

/// Change a devotee's category (DEV-08), with the reason kept in history.
class CategoryChangeDialog extends StatefulWidget {
  const CategoryChangeDialog({
    required this.categories,
    this.currentId,
    super.key,
  });

  final List<Category> categories;
  final String? currentId;

  @override
  State<CategoryChangeDialog> createState() => _CategoryChangeDialogState();
}

class _CategoryChangeDialogState extends State<CategoryChangeDialog> {
  static const _none = '';
  late String? _picked = widget.currentId;
  final _reason = TextEditingController();
  bool _showErrors = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get _sameAsNow =>
      _picked == null ||
      (_picked == _none && widget.currentId == null) ||
      _picked == widget.currentId;

  void _submit() {
    if (_sameAsNow || _reason.text.trim().isEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    Navigator.pop<CategoryChoice>(context, (
      categoryId: _picked == _none ? null : _picked,
      reason: _reason.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    return AlertDialog(
      title: Text(l10n.categoryChange),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RadioGroup<String>(
              groupValue: _picked,
              onChanged: (v) => setState(() => _picked = v),
              child: Column(
                children: [
                  for (final c in widget.categories)
                    RadioListTile<String>(
                      key: Key('category-pick-${c.id}'),
                      value: c.id,
                      title: Text(localName(c.name, c.nameGu, lang)),
                    ),
                  if (widget.currentId != null)
                    RadioListTile<String>(
                      key: const Key('category-pick-none'),
                      value: _none,
                      title: Text(l10n.categoryNone),
                    ),
                ],
              ),
            ),
            if (_showErrors && _sameAsNow)
              Text(
                l10n.categoryPickNew,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            TextField(
              key: const Key('category-reason'),
              controller: _reason,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: l10n.reason,
                errorText: _showErrors && _reason.text.trim().isEmpty
                    ? l10n.reasonRequired
                    : null,
              ),
            ),
            Text(l10n.categoryHistoryKept),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('category-submit'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Pick one item from a list; returns its id, or null.
Future<String?> showPickDialog(
  BuildContext context, {
  required String title,
  required String empty,
  required List<({String id, String label})> items,
}) => showDialog<String>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: SizedBox(
      width: 400,
      child: items.isEmpty
          ? Text(empty)
          : ListView(
              shrinkWrap: true,
              children: [
                for (final i in items)
                  ListTile(
                    key: Key('pick-${i.id}'),
                    title: Text(i.label),
                    onTap: () => Navigator.pop(context, i.id),
                  ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(AppLocalizations.of(context).cancel),
      ),
    ],
  ),
);

/// Pick a seva level, or "not set". Returns null when cancelled.
Future<({SevaLevel? level})?> showSevaLevelDialog(
  BuildContext context, {
  required String title,
  SevaLevel? current,
}) => showDialog<({SevaLevel? level})>(
  context: context,
  builder: (context) {
    final l10n = AppLocalizations.of(context);
    return SimpleDialog(
      title: Text(title),
      children: [
        for (final level in [null, ...SevaLevel.values])
          SimpleDialogOption(
            key: Key('seva-level-${level?.code ?? 'none'}'),
            onPressed: () => Navigator.pop(context, (level: level)),
            child: Row(
              children: [
                Icon(
                  level == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(sevaLevelLabel(l10n, level)),
              ],
            ),
          ),
      ],
    );
  },
);
