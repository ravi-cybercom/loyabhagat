import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_plan.dart';
import '../../core/family/family_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'devotee_family_section.dart' show FamilyPickerDialog;
import 'family_widgets.dart';

/// What the add-devotee form has collected about the family. The form owns
/// it; [RelativesEditor] shows and changes it.
class FamilyEntry extends ChangeNotifier {
  FamilyEntry({required this.surname, required this.surnameGu}) {
    surname.addListener(_followSurname);
    _followSurname();
  }

  /// The form's own surname fields: a new family is named after them.
  final TextEditingController surname;
  final TextEditingController surnameGu;

  final newName = TextEditingController();
  final relatives = <RelativeDraft>[];
  bool linkRelatives = true;
  String membershipType = 'birth';

  /// A family searched for by hand, offered beside the relatives' own.
  FamilySummary? searched;

  /// The user's own choice; null follows the relatives. [_newFamily] starts
  /// a new one.
  String? _choice;
  bool _nameEdited = false;
  static const _newFamily = '';

  void _followSurname() {
    if (_nameEdited) return;
    final s = surname.text.trim();
    // Stored in the English name field, so not translated.
    newName.text = s.isEmpty ? '' : '$s family';
  }

  void nameEdited() => _nameEdited = true;

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  /// The families on offer, by id.
  Map<String, String> options(String lang) => {
    for (final r in relatives)
      for (final m in r.families) m.familyId: m.name(lang),
    if (searched != null) searched!.id: searched!.displayName(lang),
  };

  void choose(String id) => update(() => _choice = id);

  void chooseSearched(FamilySummary f) => update(() {
    searched = f;
    _choice = f.id;
  });

  void clearSearched() => update(() {
    if (_choice == searched?.id) _choice = null;
    searched = null;
  });

  /// The family to join, or [_newFamily].
  String selected(String? gender) {
    final c = _choice;
    if (c == _newFamily || (c != null && options('en').containsKey(c))) {
      return c!;
    }
    return suggestedFamily(relatives, gender)?.familyId ??
        searched?.id ??
        _newFamily;
  }

  /// The name of the family everyone is saved in.
  String familyName(String? gender, String lang) {
    final id = selected(gender);
    return options(lang)[id] ?? newName.text.trim();
  }

  bool isNew(String? gender) => selected(gender) == _newFamily;

  /// The plan to save, or null when no family was entered.
  FamilyPlan? plan(String? gender) {
    if (relatives.isEmpty && searched == null) return null;
    final id = selected(gender);
    final gu = surnameGu.text.trim();
    return FamilyPlan(
      familyId: id == _newFamily ? null : id,
      newFamilyName: id == _newFamily ? newName.text.trim() : null,
      newFamilyNameGu: id == _newFamily && !_nameEdited && gu.isNotEmpty
          ? '$gu પરિવાર'
          : null,
      membershipType: relatives.isEmpty ? membershipType : null,
      linkRelatives: linkRelatives && canLinkTogether(relatives),
      relatives: List.of(relatives),
    );
  }

  @override
  void dispose() {
    surname.removeListener(_followSurname);
    newName.dispose();
    super.dispose();
  }
}

/// The family part of the add-devotee form: buttons for the close relatives,
/// the people entered so far, and the family everyone is saved in.
class RelativesEditor extends ConsumerWidget {
  const RelativesEditor({
    required this.entry,
    required this.gender,
    required this.fatherName,
    super.key,
  });

  final FamilyEntry entry;

  /// The new devotee's gender, once chosen.
  final String? gender;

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
        surname: entry.surname.text.trim(),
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

  Future<void> _search(BuildContext context) async {
    final f = await showDialog<FamilySummary>(
      context: context,
      builder: (_) => const FamilyPickerDialog(),
    );
    if (f != null) entry.chooseSearched(f);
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
          if (entry.relatives.isNotEmpty)
            ..._familyChoice(context, l10n, lang)
          else if (entry.searched case final f?) ...[
            Card(
              child: ListTile(
                key: const Key('family-chosen'),
                leading: const Icon(Icons.family_restroom_outlined),
                title: Text(f.displayName(lang)),
                subtitle: Text(f.code),
                trailing: IconButton(
                  tooltip: l10n.remove,
                  icon: const Icon(Icons.clear),
                  onPressed: entry.clearSearched,
                ),
              ),
            ),
            DropdownButtonFormField<String>(
              key: const Key('family-belongs'),
              initialValue: entry.membershipType,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.familyMembershipType),
              items: [
                for (final t in ['birth', 'marriage', 'adoption', 'other'])
                  DropdownMenuItem(
                    value: t,
                    child: Text(membershipTypeLabel(l10n, t)),
                  ),
              ],
              onChanged: (v) => entry.update(() => entry.membershipType = v!),
            ),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('family-choose-existing'),
                icon: const Icon(Icons.family_restroom_outlined),
                label: Text(l10n.familyChooseExisting),
                onPressed: () => _search(context),
              ),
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
    final own = r.mainFamily;
    final target = entry.selected(gender);
    final status = r.existing == null
        ? l10n.relativeNotRecorded
        : own == null
        ? r.existing!.code
        : r.families.any((m) => m.familyId == target)
        ? '${r.existing!.code}, ${own.name(lang)}'
        : l10n.relativeStaysIn(own.name(lang));
    return ListTile(
      key: Key('relative-row-$i'),
      leading: CircleAvatar(
        backgroundColor: AppColors.of(context).raised,
        foregroundColor: AppColors.of(context).text2,
        child: Text(r.name.characters.first),
      ),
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

  List<Widget> _familyChoice(
    BuildContext context,
    AppLocalizations l10n,
    String lang,
  ) => [
    InputDecorator(
      decoration: InputDecoration(labelText: l10n.familySaveIn),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const Key('family-choice'),
          value: entry.selected(gender),
          isExpanded: true,
          isDense: true,
          items: [
            DropdownMenuItem(
              value: FamilyEntry._newFamily,
              child: Text(l10n.familySaveNew),
            ),
            for (final o in entry.options(lang).entries)
              DropdownMenuItem(value: o.key, child: Text(o.value)),
          ],
          onChanged: (v) => entry.choose(v!),
        ),
      ),
    ),
    if (entry.isNew(gender))
      TextFormField(
        key: const Key('new-family-name'),
        controller: entry.newName,
        textCapitalization: TextCapitalization.words,
        maxLength: 120,
        decoration: InputDecoration(
          labelText: l10n.familyName,
          counterText: '',
        ),
        validator: (v) =>
            (v ?? '').trim().isEmpty ? l10n.familyNameRequired : null,
        onChanged: (_) => entry.nameEdited(),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('family-choose-other'),
        icon: const Icon(Icons.search),
        label: Text(l10n.familyOtherExisting),
        onPressed: () => _search(context),
      ),
    ),
    if (canLinkTogether(entry.relatives))
      CheckboxListTile(
        key: const Key('family-link-relatives'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: entry.linkRelatives,
        title: Text(l10n.familyLinkRelatives),
        subtitle: Text(l10n.familyLinkRelativesHelp),
        onChanged: (v) => entry.update(() => entry.linkRelatives = v!),
      ),
  ];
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
  bool _busy = false;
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

  Future<void> _save(List<RelationshipType> types) async {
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
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final family = await ref
          .read(familyRepositoryProvider)
          .devoteeFamily(who.id);
      if (!mounted) return;
      Navigator.pop(
        context,
        RelativeDraft.existing(
          type,
          who,
          families: family.currentFamilies.toList(),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                  OutlinedButton.icon(
                    key: const Key('relative-entry-pick'),
                    icon: const Icon(Icons.person_search_outlined),
                    label: Text(_existing?.fullName ?? l10n.relativePick),
                    onPressed: () async {
                      final d = await pickDevotee(
                        context,
                        title: l10n.relativePick,
                      );
                      if (d != null) {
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
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    key: const Key('relative-entry-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('relative-entry-save'),
          onPressed: _busy ? null : () => _save(types),
          child: Text(widget.initial == null ? l10n.add : l10n.save),
        ),
      ],
    );
  }
}
