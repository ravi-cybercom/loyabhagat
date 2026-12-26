import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../core/family/relative_draft.dart';
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'family_widgets.dart';
import '../../shared/ui.dart';

/// The relatives entered on the add-devotee form. The form owns it;
/// [RelativesEditor] shows and changes it.
class RelativesEntry extends ChangeNotifier {
  final relatives = <RelativeDraft>[];

  /// Whether the user wants the relatives linked to each other as well.
  bool link = true;

  bool get linkTogether => link && canLinkTogether(relatives);

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }
}

/// The relatives part of the add-devotee form: buttons for the close
/// relatives, and the people entered so far.
class RelativesEditor extends ConsumerWidget {
  const RelativesEditor({
    required this.entry,
    required this.gender,
    required this.surname,
    required this.fatherName,
    super.key,
  });

  final RelativesEntry entry;

  /// The new devotee's gender, once chosen.
  final String? gender;

  /// The form's surname field: a new relative starts with the same one.
  final TextEditingController surname;

  /// The form's father's name field, to start a new father from.
  final TextEditingController fatherName;

  Future<void> _edit(
    BuildContext context, {
    String? code,
    RelativeDraft? existing,
  }) async {
    final saved = await showDialog<RelativeDraft>(
      context: context,
      builder: (_) => RelativeEntryDialog(
        typeCode: code,
        initial: existing,
        devoteeGender: gender,
        surname: surname.text.trim(),
        fatherName: fatherName.text.trim(),
        takenIds: {
          for (final r in entry.relatives)
            if (!identical(r, existing)) ?r.existing?.id,
        },
      ),
    );
    if (saved == null) return;
    entry.update(() {
      final i = existing == null ? -1 : entry.relatives.indexOf(existing);
      if (i < 0) {
        entry.relatives.add(saved);
      } else {
        entry.relatives[i] = saved;
      }
    });
    if (saved.type.code == 'father' && fatherName.text.trim().isEmpty) {
      fatherName.text = saved.name;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final types = ref.watch(relationshipTypesProvider(false));
    return ListenableBuilder(
      listenable: entry,
      builder: (context, _) => Column(
        spacing: AppSpace.field,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.relativesHelp,
            style: TextStyle(color: AppColors.of(context).text2),
          ),
          if (entry.relatives.isNotEmpty)
            Card(
              child: Column(
                children: [
                  for (final (i, r) in entry.relatives.indexed)
                    _relativeRow(context, l10n, lang, i, r),
                ],
              ),
            ),
          switch (types) {
            AsyncValue(:final value?) => _addButtons(
              context,
              l10n,
              lang,
              value,
            ),
            AsyncValue(:final error?) => Text('$error'),
            _ => const LinearProgressIndicator(),
          },
          if (canLinkTogether(entry.relatives))
            CheckboxListTile(
              key: const Key('link-relatives'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: entry.link,
              title: Text(l10n.familyLinkRelatives),
              subtitle: Text(l10n.familyLinkRelativesHelp),
              onChanged: (v) => entry.update(() => entry.link = v!),
            ),
        ],
      ),
    );
  }

  Widget _relativeRow(
    BuildContext context,
    AppLocalizations l10n,
    String lang,
    int i,
    RelativeDraft r,
  ) {
    final status = r.existing?.code ?? l10n.relativeNotRecorded;
    return ListTile(
      key: Key('relative-row-$i'),
      leading: PersonAvatar(name: r.name),
      title: Text(r.name),
      subtitle: Text('${r.type.label(lang)}, $status'),
      onTap: () => _edit(context, existing: r),
      trailing: IconButton(
        key: Key('relative-remove-$i'),
        tooltip: l10n.remove,
        icon: const Icon(Icons.delete_outline),
        onPressed: () => entry.update(() => entry.relatives.removeAt(i)),
      ),
    );
  }

  Widget _addButtons(
    BuildContext context,
    AppLocalizations l10n,
    String lang,
    List<RelationshipType> types,
  ) {
    // Only one of each of these; brothers, sisters and children can repeat.
    bool taken(String code) =>
        const ['father', 'mother', 'husband', 'wife'].contains(code) &&
        entry.relatives.any((r) => r.type.code == code);
    final codes = [
      'father',
      'mother',
      'brother',
      'sister',
      if (gender == 'female') 'husband',
      if (gender == 'male') 'wife',
      'son',
      'daughter',
    ];
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        for (final code in codes)
          for (final t in types)
            if (t.code == code && !taken(code))
              ActionChip(
                key: Key('relative-add-$code'),
                avatar: const Icon(Icons.add, size: 18),
                label: Text(t.label(lang)),
                onPressed: () => _edit(context, code: code),
              ),
        ActionChip(
          key: const Key('relative-add-other'),
          avatar: const Icon(Icons.add, size: 18),
          label: Text(l10n.relativeOther),
          onPressed: () => _edit(context),
        ),
      ],
    );
  }
}

/// Enters one relative of a devotee who is being added: a new person, or
/// someone already recorded. Pops with a [RelativeDraft]; saves nothing.
class RelativeEntryDialog extends ConsumerStatefulWidget {
  const RelativeEntryDialog({
    required this.devoteeGender,
    required this.surname,
    required this.fatherName,
    required this.takenIds,
    this.typeCode,
    this.initial,
    super.key,
  });

  /// The relationship to start with; null lets the user choose.
  final String? typeCode;
  final RelativeDraft? initial;
  final String? devoteeGender;
  final String surname;
  final String fatherName;

  /// Devotees already in the list.
  final Set<String> takenIds;

  @override
  ConsumerState<RelativeEntryDialog> createState() =>
      _RelativeEntryDialogState();
}

class _RelativeEntryDialogState extends ConsumerState<RelativeEntryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final DevoteeDraft? _start = widget.initial?.person;
  late String? _code = widget.initial?.type.code ?? widget.typeCode;
  late bool _recorded = widget.initial?.existing != null;
  late DevoteeSummary? _existing = widget.initial?.existing;
  late final _first = TextEditingController(
    text: _start?.firstName ?? _fatherFirstName,
  );
  late final _middle = TextEditingController(text: _start?.middleName);
  late final _surname = TextEditingController(
    text: _start?.surname ?? widget.surname,
  );
  late final _mobile = TextEditingController(
    text: _start?.contacts.firstOrNull?.value,
  );
  late String? _gender = _start?.gender;
  late DateTime? _dob = _start?.dateOfBirth;
  String? _error;

  /// "Ramesh Patel" typed as the father's name starts the father off.
  String? get _fatherFirstName => widget.typeCode == 'father'
      ? widget.fatherName.split(RegExp(r'\s+')).first
      : null;

  @override
  void dispose() {
    for (final c in [_first, _middle, _surname, _mobile]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save(List<RelationshipType> types) {
    final l10n = AppLocalizations.of(context);
    final fieldsOk = _formKey.currentState!.validate();
    final type = types.where((t) => t.code == _code).firstOrNull;
    if (type == null) {
      setState(() => _error = l10n.relativeTypeRequired);
      return;
    }
    if (!_recorded) {
      final gender = type.fromGender ?? _gender;
      if (gender == null) {
        setState(() => _error = l10n.relativeGenderRequired);
        return;
      }
      if (!fieldsOk) return;
      final middle = _middle.text.trim();
      final mobile = normalizePhone(_mobile.text);
      Navigator.pop(
        context,
        RelativeDraft.added(
          type,
          DevoteeDraft(
            firstName: _first.text.trim(),
            middleName: middle.isEmpty ? null : middle,
            surname: _surname.text.trim(),
            gender: gender,
            dateOfBirth: _dob,
            contacts: [
              if (mobile != null)
                Contact(
                  type: ContactType.mobile,
                  value: mobile,
                  isPrimary: true,
                ),
            ],
          ),
        ),
      );
      return;
    }
    final who = _existing;
    if (who == null) {
      setState(() => _error = l10n.relativePersonRequired);
      return;
    }
    if (widget.takenIds.contains(who.id)) {
      setState(() => _error = l10n.relativeTwice(who.fullName));
      return;
    }
    if (!type.fitsGender(who.gender)) {
      setState(() => _error = l10n.relativeGenderMismatch(who.fullName));
      return;
    }
    Navigator.pop(context, RelativeDraft.existing(type, who));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final types = ref.watch(relationshipTypesProvider(false)).value ?? const [];
    final type = types.where((t) => t.code == _code).firstOrNull;
    String? required(String? v) =>
        (v ?? '').trim().isEmpty ? l10n.fieldRequired : null;

    return AlertDialog(
      title: Text(l10n.relativeAddTitle),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              spacing: AppSpace.field,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Room for the first field's floating label.
                const SizedBox.shrink(),
                DropdownButtonFormField<String>(
                  key: const Key('relative-entry-type'),
                  initialValue: type?.code,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.relativeRelation),
                  items: [
                    for (final t in types)
                      // A man has no husband, a woman no wife.
                      if (t.kind != 'spouse' ||
                          t.code == _code ||
                          t.fromGender != widget.devoteeGender)
                        DropdownMenuItem(
                          value: t.code,
                          child: Text(t.label(lang)),
                        ),
                  ],
                  onChanged: (v) => setState(() => _code = v),
                ),
                SegmentedButton<bool>(
                  key: const Key('relative-entry-kind'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text(l10n.relativeNew)),
                    ButtonSegment(
                      value: true,
                      label: Text(l10n.relativeExisting),
                    ),
                  ],
                  selected: {_recorded},
                  onSelectionChanged: (s) => setState(() {
                    _recorded = s.first;
                    _error = null;
                  }),
                ),
                if (_recorded)
                  PickerField(
                    key: const Key('relative-entry-pick'),
                    label: l10n.relativePick,
                    value: _existing?.fullName,
                    helperText: _existing?.code,
                    icon: Icons.person_search_outlined,
                    onTap: () async {
                      final d = await pickDevotee(
                        context,
                        title: l10n.relativePick,
                      );
                      if (d != null && mounted) {
                        setState(() {
                          _existing = d;
                          _error = null;
                        });
                      }
                    },
                  )
                else ...[
                  TextFormField(
                    key: const Key('relative-entry-first'),
                    controller: _first,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeFirstName,
                    ),
                    validator: required,
                  ),
                  TextFormField(
                    key: const Key('relative-entry-middle'),
                    controller: _middle,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeMiddleName,
                    ),
                  ),
                  TextFormField(
                    key: const Key('relative-entry-surname'),
                    controller: _surname,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: l10n.devoteeSurname),
                    validator: required,
                  ),
                  if (type != null && type.fromGender == null)
                    SegmentedButton<String>(
                      key: const Key('relative-entry-gender'),
                      emptySelectionAllowed: true,
                      segments: [
                        ButtonSegment(
                          value: 'male',
                          label: Text(l10n.genderMale),
                        ),
                        ButtonSegment(
                          value: 'female',
                          label: Text(l10n.genderFemale),
                        ),
                      ],
                      selected: {?_gender},
                      onSelectionChanged: (s) =>
                          setState(() => _gender = s.firstOrNull),
                    ),
                  TextFormField(
                    key: const Key('relative-entry-mobile'),
                    controller: _mobile,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: l10n.relativeMobile,
                      hintText: '98765 43210',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty || normalizePhone(v!) != null
                        ? null
                        : l10n.devoteePhoneInvalid,
                  ),
                  DateField(
                    fieldKey: const Key('relative-entry-dob'),
                    label: l10n.devoteeDob,
                    value: _dob,
                    emptyText: l10n.notSet,
                    onChanged: (v) => setState(() => _dob = v),
                  ),
                ],
                if (_error != null)
                  FormError(_error!, key: const Key('relative-entry-error')),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('relative-entry-save'),
          onPressed: () => _save(types),
          child: Text(widget.initial == null ? l10n.add : l10n.save),
        ),
      ],
    );
  }
}
