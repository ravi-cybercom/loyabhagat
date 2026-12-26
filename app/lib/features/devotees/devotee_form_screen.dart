import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/family/family_providers.dart';
import '../../core/family/relative_draft.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../families/relatives_editor.dart';
import '../geography/geo_widgets.dart';
import 'devotee_dialogs.dart';
import 'devotee_labels.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../shared/layout.dart';

/// Add a devotee (DEV-03), or edit one when [devoteeId] is given (DEV-04).
/// With [relativeOf] and [relationCode] the new devotee starts as that
/// devotee's father, say, and is linked to them when saved.
class DevoteeFormScreen extends ConsumerWidget {
  const DevoteeFormScreen({
    this.devoteeId,
    this.relativeOf,
    this.relationCode,
    super.key,
  });

  final String? devoteeId;
  final String? relativeOf;
  final String? relationCode;

  Widget _newRelative(BuildContext context, WidgetRef ref, String of) {
    final types = ref.watch(relationshipTypesProvider(false));
    final detail = ref.watch(devoteeDetailProvider(of));
    // Loaded once: a later reload must not start the form again.
    final ready = types.hasValue && detail.hasValue;
    final known = ready ? detail.value! : null;
    final type = types.value?.where((t) => t.code == relationCode).firstOrNull;
    final reverseId = known?.personal.gender == 'male'
        ? type?.inverseMaleId
        : type?.inverseFemaleId;
    final reverse = types.value?.where((t) => t.id == reverseId).firstOrNull;
    if (known != null) {
      return _DevoteeForm(
        existing: null,
        start: type == null || reverse == null
            ? null
            : DevoteeDraft(
                surname: type.kind == 'parent' ? known.personal.surname : '',
                gender: type.fromGender,
              ),
        relative: reverse == null
            ? null
            : RelativeDraft.existing(
                reverse,
                DevoteeSummary(
                  id: known.id,
                  code: known.code,
                  fullName: known.fullName,
                  fullNameGu: known.fullNameGu,
                  gender: known.personal.gender!,
                ),
              ),
      );
    }
    return PageScaffold(
      title: AppLocalizations.of(context).devoteeAdd,
      body: AsyncView<Object?>(
        value: detail.hasValue ? types : detail,
        onRetry: () => ref
          ..invalidate(devoteeDetailProvider(of))
          ..invalidate(relationshipTypesProvider),
        builder: (_) => const SizedBox.shrink(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final id = devoteeId;
    if (id == null) {
      final of = relativeOf;
      return of == null
          ? const _DevoteeForm(existing: null)
          : _newRelative(context, ref, of);
    }
    final detail = ref.watch(devoteeDetailProvider(id));
    final d = detail.value;
    if (d != null && d.canEdit && !d.isArchived) {
      return _DevoteeForm(existing: d);
    }
    return PageScaffold(
      title: l10n.devoteeEditTitle,
      body: AsyncView(
        value: detail,
        onRetry: () => ref.invalidate(devoteeDetailProvider(id)),
        builder: (_) =>
            EmptyState(icon: Icons.lock_outline, text: l10n.devoteeCannotEdit),
      ),
    );
  }
}

class _ContactRow {
  _ContactRow({
    this.type = ContactType.mobile,
    String value = '',
    this.whatsapp = false,
    this.primary = false,
  }) : controller = TextEditingController(text: value);

  factory _ContactRow.from(Contact c) => _ContactRow(
    type: c.type,
    value: c.type.isPhone ? formatPhone(c.value) : c.value,
    whatsapp: c.isWhatsapp,
    primary: c.isPrimary,
  );

  ContactType type;
  final TextEditingController controller;
  bool whatsapp;
  bool primary;
}

class _DevoteeForm extends ConsumerStatefulWidget {
  const _DevoteeForm({required this.existing, this.start, this.relative});

  final DevoteeDetail? existing;

  /// What a new devotee starts with.
  final DevoteeDraft? start;

  /// Someone already in the list of relatives.
  final RelativeDraft? relative;

  @override
  ConsumerState<_DevoteeForm> createState() => _DevoteeFormState();
}

class _DevoteeFormState extends ConsumerState<_DevoteeForm> {
  final _formKey = GlobalKey<FormState>();
  late final DevoteeDraft _start =
      widget.existing?.personal ?? widget.start ?? const DevoteeDraft();
  late final _first = TextEditingController(text: _start.firstName);
  late final _middle = TextEditingController(text: _start.middleName);
  late final _surname = TextEditingController(text: _start.surname);
  late final _firstGu = TextEditingController(text: _start.firstNameGu);
  late final _middleGu = TextEditingController(text: _start.middleNameGu);
  late final _surnameGu = TextEditingController(text: _start.surnameGu);
  late final _father = TextEditingController(text: _start.fatherName);
  late final _education = TextEditingController(text: _start.education);
  late final _occupation = TextEditingController(text: _start.occupation);
  late final _joinedText = TextEditingController(
    text: _start.joinedThroughText,
  );
  late final _notes = TextEditingController(text: _start.notes);
  late String? _gender = _start.gender;
  late DateTime? _dob = _start.dateOfBirth;
  late bool _dobApprox = _start.dobIsApproximate;
  late String? _blood = _start.bloodGroup;
  late DateTime? _joinedOn = _start.joinedOn;
  late String? _joinedThroughId = _start.joinedThroughId;
  late String? _joinedThroughName = widget.existing?.joinedThroughName;
  late final Set<String> _languages = {..._start.languages};
  late final Map<VehicleType, int> _vehicles = {..._start.vehicles};
  late final List<_ContactRow> _contacts = _start.contacts.isEmpty
      ? [_ContactRow(primary: true)]
      : [for (final c in _start.contacts) _ContactRow.from(c)];
  late final _relatives = RelativesEntry()
    ..relatives.addAll([?widget.relative])
    ..addListener(() {
      if (mounted && !_unsaved) setState(() => _unsaved = true);
    });
  String? _branchId;
  bool _busy = false;
  String? _error;
  bool _genderMissing = false;
  final _genderField = GlobalKey();

  /// Something has been changed and not saved.
  bool _unsaved = false;

  bool get _isNew => widget.existing == null;

  @override
  void dispose() {
    _relatives.dispose();
    for (final c in [
      _first,
      _middle,
      _surname,
      _firstGu,
      _middleGu,
      _surnameGu,
      _father,
      _education,
      _occupation,
      _joinedText,
      _notes,
      for (final r in _contacts) r.controller,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _unsaved = true;
  });

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  /// Contact rows with a value, normalised. Null if one is not valid.
  List<Contact>? _contactList() {
    final out = <Contact>[];
    for (final r in _contacts) {
      final raw = r.controller.text.trim();
      if (raw.isEmpty) continue;
      final value = r.type.isPhone
          ? normalizePhone(raw)
          : (isValidEmail(raw) ? raw.toLowerCase() : null);
      if (value == null) return null;
      final mobile = r.type == ContactType.mobile;
      out.add(
        Contact(
          type: r.type,
          value: value,
          isWhatsapp: mobile && r.whatsapp,
          isPrimary: mobile && r.primary,
        ),
      );
    }
    return out;
  }

  String? _contactError(_ContactRow r) {
    final l10n = AppLocalizations.of(context);
    final raw = r.controller.text.trim();
    if (raw.isEmpty) return null;
    if (r.type.isPhone) {
      return normalizePhone(raw) == null ? l10n.devoteePhoneInvalid : null;
    }
    return isValidEmail(raw) ? null : l10n.errorInvalidEmail;
  }

  /// Adding relatives needs the family permissions as well.
  bool get _canAddRelatives {
    final p = ref.watch(permissionsProvider);
    return _isNew &&
        p.has(Permission.familyRead) &&
        p.has(Permission.familyManage);
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _genderMissing = _gender == null);
    final invalid = _formKey.currentState!.validateGranularly();
    final contacts = _contactList();
    if (invalid.isNotEmpty || _gender == null || contacts == null) {
      setState(() => _error = l10n.devoteeFixErrors);
      final named =
          _first.text.trim().isNotEmpty && _surname.text.trim().isNotEmpty;
      if (_gender == null && named) {
        showField(_genderField.currentContext!);
      } else {
        showFirstInvalid(invalid);
      }
      return;
    }
    if (_isNew && _branchId == null) {
      setState(() => _error = l10n.devoteeBranchRequired);
      return;
    }
    if (_relatives.relatives.any(
      (r) => r.type.kind == 'spouse' && r.type.fromGender == _gender,
    )) {
      setState(() => _error = l10n.relativeSpouseGender);
      return;
    }
    final draft = DevoteeDraft(
      firstName: _first.text.trim(),
      middleName: _opt(_middle),
      surname: _surname.text.trim(),
      firstNameGu: _opt(_firstGu),
      middleNameGu: _opt(_middleGu),
      surnameGu: _opt(_surnameGu),
      fatherName: _opt(_father),
      gender: _gender,
      dateOfBirth: _dob,
      dobIsApproximate: _dob != null && _dobApprox,
      education: _opt(_education),
      occupation: _opt(_occupation),
      bloodGroup: _blood,
      joinedOn: _joinedOn,
      joinedThroughId: _joinedThroughId,
      joinedThroughText: _joinedThroughId == null ? _opt(_joinedText) : null,
      notes: _opt(_notes),
      contacts: contacts,
      languages: _languages.toList(),
      vehicles: _vehicles,
      branchId: _isNew ? _branchId : null,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(devoteeRepositoryProvider);
    try {
      if (_isNew) {
        final relatives = _relatives.relatives;
        final id = relatives.isEmpty
            ? await repo.create(draft)
            : await ref
                  .read(familyRepositoryProvider)
                  .createDevoteeWithRelatives(
                    draft,
                    relatives,
                    linkTogether: _relatives.linkTogether,
                  );
        if (!mounted) return;
        ref.invalidate(familyTreeProvider);
        _unsaved = false;
        showMessage(context, l10n.saved);
        context.pushReplacement('/devotees/$id');
      } else {
        await repo.update(widget.existing!.id, draft);
        if (!mounted) return;
        ref.invalidate(familyTreeProvider);
        _unsaved = false;
        showMessage(context, l10n.saved);
        context.pop(true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickJoinedThrough() async {
    final picked = await showDialog<DevoteeSummary>(
      context: context,
      builder: (_) => DevoteePickerDialog(excludeId: widget.existing?.id),
    );
    if (picked != null && mounted) {
      _change(() {
        _joinedThroughId = picked.id;
        _joinedThroughName = picked.fullName;
      });
    }
  }

  void _setPrimary(_ContactRow row) => _change(() {
    for (final r in _contacts) {
      r.primary = identical(r, row);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String? required(String? v) =>
        (v ?? '').trim().isEmpty ? l10n.fieldRequired : null;

    return UnsavedGuard(
      unsaved: _unsaved && !_busy,
      child: PageScaffold(
        title: _isNew ? l10n.devoteeAdd : l10n.devoteeEditTitle,
        maxWidth: PageSize.form,
        bottomBar: FormActionBar(
          buttonKey: const Key('devotee-save'),
          label: l10n.save,
          busy: _busy,
          error: _error,
          errorKey: const Key('devotee-form-error'),
          onPressed: _save,
        ),
        // A Column, not a lazy ListView: rows come and go (contacts, the
        // approximate-date box, the error line) and each field must keep its
        // own state when they do.
        body: Form(
          key: _formKey,
          onChanged: () {
            if (!_unsaved) setState(() => _unsaved = true);
          },
          child: SingleChildScrollView(
            key: const Key('devotee-form-scroll'),
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              AppSpace.sm,
              AppSpace.page,
              AppSpace.lg,
            ),
            child: FormGroups(
              groups: [
                FormGroup(l10n.devoteeName, [
                  TextFormField(
                    key: const Key('devotee-first'),
                    controller: _first,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeFirstName,
                    ),
                    validator: required,
                  ),
                  TextFormField(
                    controller: _middle,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeMiddleName,
                    ),
                  ),
                  TextFormField(
                    key: const Key('devotee-surname'),
                    controller: _surname,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: l10n.devoteeSurname),
                    validator: required,
                  ),
                  TextFormField(
                    controller: _firstGu,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeFirstNameGu,
                    ),
                  ),
                  TextFormField(
                    controller: _middleGu,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeMiddleNameGu,
                    ),
                  ),
                  TextFormField(
                    controller: _surnameGu,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeSurnameGu,
                    ),
                  ),
                  TextFormField(
                    controller: _father,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: l10n.devoteeFather),
                  ),
                ]),
                FormGroup(l10n.devoteeGender, titleKey: _genderField, [
                  SegmentedButton<String>(
                    key: const Key('devotee-gender'),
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
                    onSelectionChanged: (s) => _change(() {
                      _gender = s.firstOrNull;
                      _genderMissing = false;
                    }),
                  ),
                  if (_genderMissing)
                    Text(
                      l10n.fieldRequired,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ]),
                FormGroup(l10n.devoteeOverview, [
                  DateField(
                    label: l10n.devoteeDob,
                    value: _dob,
                    emptyText: l10n.notSet,
                    initialDate: DateTime(DateTime.now().year - 30),
                    onChanged: (d) => _change(() => _dob = d),
                  ),
                  if (_dob != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _dobApprox,
                      title: Text(l10n.devoteeDobApproximate),
                      onChanged: (v) => _change(() => _dobApprox = v!),
                    ),
                  DropdownButtonFormField<String>(
                    initialValue: _blood,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeBloodGroup,
                    ),
                    items: [
                      DropdownMenuItem(child: Text(l10n.notSet)),
                      for (final g in bloodGroups)
                        DropdownMenuItem(value: g, child: Text(g)),
                    ],
                    onChanged: (v) => setState(() => _blood = v),
                  ),
                  TextFormField(
                    controller: _education,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeEducation,
                    ),
                  ),
                  TextFormField(
                    controller: _occupation,
                    decoration: InputDecoration(
                      labelText: l10n.devoteeOccupation,
                    ),
                  ),
                ]),
                FormGroup(l10n.devoteeContacts, [
                  for (final r in _contacts) _contactEditor(l10n, r),
                  FullWidth(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('contact-add'),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.devoteeContactAdd),
                        onPressed: () => _change(
                          () => _contacts.add(
                            _ContactRow(
                              primary: !_contacts.any((r) => r.primary),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
                if (_isNew)
                  FormGroup(l10n.devoteeBranch, [_branchPicker(l10n)]),
                if (_canAddRelatives)
                  FormGroup(l10n.devoteeRelatives, [
                    FullWidth(
                      child: RelativesEditor(
                        entry: _relatives,
                        gender: _gender,
                        surname: _surname,
                        fatherName: _father,
                      ),
                    ),
                  ]),
                FormGroup(l10n.devoteeJoining, [
                  DateField(
                    label: l10n.devoteeJoinedOn,
                    value: _joinedOn,
                    emptyText: l10n.notSet,
                    onChanged: (d) => _change(() => _joinedOn = d),
                  ),
                  if (_joinedThroughId != null)
                    PickerField(
                      label: l10n.devoteeJoinedThrough,
                      value: _joinedThroughName ?? '',
                      icon: Icons.person_search_outlined,
                      onTap: _pickJoinedThrough,
                      onClear: () => _change(() {
                        _joinedThroughId = null;
                        _joinedThroughName = null;
                      }),
                    )
                  else ...[
                    TextFormField(
                      controller: _joinedText,
                      decoration: InputDecoration(
                        labelText: l10n.devoteeJoinedThrough,
                        helperText: l10n.devoteeJoinedThroughHelp,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.person_search_outlined),
                        label: Text(l10n.devoteePickDevotee),
                        onPressed: _pickJoinedThrough,
                      ),
                    ),
                  ],
                ]),
                FormGroup(l10n.devoteeLanguages, [
                  FullWidth(child: _languagePicker()),
                ]),
                FormGroup(l10n.devoteeVehicles, [
                  for (final t in VehicleType.values) _vehicleRow(l10n, t),
                ]),
                FormGroup(l10n.devoteeNotes, [
                  FullWidth(
                    child: TextFormField(
                      controller: _notes,
                      maxLines: 4,
                      decoration: InputDecoration(labelText: l10n.devoteeNotes),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The main number is a mobile: when it goes, the next one takes over.
  void _keepOnePrimary() {
    final mobiles = _contacts.where((r) => r.type == ContactType.mobile);
    if (mobiles.isNotEmpty && !mobiles.any((r) => r.primary)) {
      mobiles.first.primary = true;
    }
  }

  Widget _contactEditor(AppLocalizations l10n, _ContactRow r) {
    final index = _contacts.indexOf(r);
    final mobile = r.type == ContactType.mobile;
    return Card(
      key: ObjectKey(r),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.md,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<ContactType>(
                    initialValue: r.type,
                    isExpanded: true,
                    items: [
                      for (final t in ContactType.values)
                        DropdownMenuItem(
                          value: t,
                          child: Text(contactTypeLabel(l10n, t)),
                        ),
                    ],
                    onChanged: (t) => _change(() {
                      r.type = t!;
                      if (t != ContactType.mobile) {
                        r.whatsapp = false;
                        r.primary = false;
                      }
                      _keepOnePrimary();
                    }),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                IconButton(
                  tooltip: l10n.remove,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _change(() {
                    _contacts.remove(r);
                    r.controller.dispose();
                    _keepOnePrimary();
                  }),
                ),
              ],
            ),
            TextFormField(
              key: Key('contact-value-$index'),
              controller: r.controller,
              keyboardType: r.type.isPhone
                  ? TextInputType.phone
                  : TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(
                prefixIcon: Icon(
                  r.type.isPhone ? Icons.phone_outlined : Icons.mail_outline,
                ),
                hintText: r.type.isPhone ? '98765 43210' : 'name@example.com',
              ),
              validator: (_) => _contactError(r),
            ),
            if (mobile)
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                children: [
                  FilterChip(
                    key: Key('contact-whatsapp-$index'),
                    label: Text(l10n.devoteeContactWhatsapp),
                    selected: r.whatsapp,
                    onSelected: (v) => _change(() => r.whatsapp = v),
                  ),
                  ChoiceChip(
                    key: Key('contact-primary-$index'),
                    label: Text(l10n.devoteeContactPrimary),
                    selected: r.primary,
                    onSelected: (_) => _setPrimary(r),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _branchPicker(AppLocalizations l10n) {
    final lang = languageOf(context);
    final branches = ref.watch(myBranchesProvider);
    return switch (branches) {
      AsyncValue(:final value?) when value.isEmpty => Text(
        l10n.devoteeNoBranches,
      ),
      AsyncValue(:final value?) => DropdownButtonFormField<String>(
        key: const Key('devotee-branch-select'),
        initialValue: _branchId,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.devoteeBranch),
        items: [
          for (final b in value)
            DropdownMenuItem(
              value: b.id,
              child: Text(localName(b.name, b.nameGu, lang)),
            ),
        ],
        validator: (v) => v == null ? l10n.devoteeBranchRequired : null,
        onChanged: (v) => setState(() => _branchId = v),
      ),
      AsyncValue(:final error?) => Text('$error'),
      _ => const LinearProgressIndicator(),
    };
  }

  Widget _languagePicker() {
    final lang = languageOf(context);
    final all = ref.watch(languagesProvider);
    return switch (all) {
      AsyncValue(:final value?) => Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final l in value)
            FilterChip(
              key: Key('language-${l.code}'),
              label: Text(lang == 'gu' ? l.nameGu : l.name),
              selected: _languages.contains(l.code),
              onSelected: (v) => _change(
                () => v ? _languages.add(l.code) : _languages.remove(l.code),
              ),
            ),
        ],
      ),
      AsyncValue(:final error?) => Text('$error'),
      _ => const LinearProgressIndicator(),
    };
  }

  Widget _vehicleRow(AppLocalizations l10n, VehicleType t) {
    final count = _vehicles[t] ?? 0;
    return Row(
      children: [
        Expanded(child: Text(vehicleLabel(l10n, t))),
        IconButton(
          tooltip: l10n.less,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: count == 0
              ? null
              : () => _change(() => _vehicles[t] = count - 1),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$count',
            key: Key('vehicle-${t.name}'),
            textAlign: TextAlign.center,
          ),
        ),
        IconButton(
          key: Key('vehicle-${t.name}-add'),
          tooltip: l10n.more,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: count >= 50
              ? null
              : () => _change(() => _vehicles[t] = count + 1),
        ),
      ],
    );
  }
}
