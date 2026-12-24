import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/family/family_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../families/relatives_editor.dart';
import '../geography/geo_widgets.dart';
import 'devotee_dialogs.dart';
import 'devotee_labels.dart';
import '../../app/theme.dart';

/// Add a devotee (DEV-03), or edit one when [devoteeId] is given (DEV-04).
class DevoteeFormScreen extends ConsumerWidget {
  const DevoteeFormScreen({this.devoteeId, super.key});

  final String? devoteeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final id = devoteeId;
    if (id == null) return const _DevoteeForm(existing: null);
    final detail = ref.watch(devoteeDetailProvider(id));
    return AsyncView(
      value: detail,
      onRetry: () => ref.invalidate(devoteeDetailProvider(id)),
      builder: (d) => d.canEdit && !d.isArchived
          ? _DevoteeForm(existing: d)
          : Scaffold(
              appBar: AppBar(),
              body: Center(child: Text(l10n.devoteeCannotEdit)),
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
  const _DevoteeForm({required this.existing});

  final DevoteeDetail? existing;

  @override
  ConsumerState<_DevoteeForm> createState() => _DevoteeFormState();
}

class _DevoteeFormState extends ConsumerState<_DevoteeForm> {
  final _formKey = GlobalKey<FormState>();
  late final DevoteeDraft _start =
      widget.existing?.personal ?? const DevoteeDraft();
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
  late final _family = FamilyEntry(surname: _surname, surnameGu: _surnameGu);
  final _scroll = ScrollController();
  String? _branchId;
  bool _busy = false;
  String? _error;
  bool _genderMissing = false;

  bool get _isNew => widget.existing == null;

  @override
  void dispose() {
    // Before the surname field it listens to.
    _family.dispose();
    _scroll.dispose();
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

  /// Shows [message] at the top of the form, and goes there: the Save button
  /// can be pressed from anywhere further down.
  void _fail(String message) {
    setState(() => _error = message);
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  /// Adding relatives needs the family permissions as well.
  bool get _canAddFamily {
    final p = ref.watch(permissionsProvider);
    return _isNew &&
        p.has(Permission.familyRead) &&
        p.has(Permission.familyManage);
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _genderMissing = _gender == null);
    final fieldsOk = _formKey.currentState!.validate();
    final contacts = _contactList();
    if (!fieldsOk || _gender == null || contacts == null) {
      _fail(l10n.devoteeFixErrors);
      return;
    }
    if (_isNew && _branchId == null) {
      _fail(l10n.devoteeBranchRequired);
      return;
    }
    if (_family.relatives.any(
      (r) => r.type.kind == 'spouse' && r.type.fromGender == _gender,
    )) {
      _fail(l10n.relativeSpouseGender);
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
        final plan = _family.plan(_gender);
        final id = plan == null
            ? await repo.create(draft)
            : await ref
                  .read(familyRepositoryProvider)
                  .createDevoteeWithFamily(draft, plan);
        if (!mounted) return;
        if (plan == null) {
          showMessage(context, l10n.saved);
        } else {
          ref.invalidate(familyListProvider);
          final name = _family.familyName(_gender, languageOf(context));
          showMessage(context, l10n.devoteeSavedInFamily(name));
        }
        context.pushReplacement('/devotees/$id');
      } else {
        await repo.update(widget.existing!.id, draft);
        if (!mounted) return;
        showMessage(context, l10n.saved);
        context.pop(true);
      }
    } catch (e) {
      if (mounted) _fail('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<DateTime?> _pickDate(DateTime? initial, {DateTime? first}) =>
      showDatePicker(
        context: context,
        initialDate: initial ?? DateTime(DateTime.now().year - 30),
        firstDate: first ?? DateTime(1900),
        lastDate: DateUtils.dateOnly(DateTime.now()),
      );

  Future<void> _pickJoinedThrough() async {
    final picked = await showDialog<DevoteeSummary>(
      context: context,
      builder: (_) => DevoteePickerDialog(excludeId: widget.existing?.id),
    );
    if (picked != null) {
      setState(() {
        _joinedThroughId = picked.id;
        _joinedThroughName = picked.fullName;
      });
    }
  }

  void _setPrimary(_ContactRow row) => setState(() {
    for (final r in _contacts) {
      r.primary = identical(r, row);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = DateFormat.yMMMd();
    String? required(String? v) =>
        (v ?? '').trim().isEmpty ? l10n.fieldRequired : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l10n.devoteeAdd : l10n.devoteeEditTitle),
        actions: [
          TextButton(
            key: const Key('devotee-save'),
            onPressed: _busy ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
      // A Column, not a lazy ListView: rows come and go (contacts, the
      // approximate-date box, the error line) and each field must keep its
      // own state when they do.
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          key: const Key('devotee-form-scroll'),
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.sm,
            AppSpace.page,
            120,
          ),
          child: Column(
            spacing: AppSpace.field,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _error!,
                    key: const Key('devotee-form-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              _Heading(l10n.devoteeName),
              TextFormField(
                key: const Key('devotee-first'),
                controller: _first,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: l10n.devoteeFirstName),
                validator: required,
              ),
              TextFormField(
                controller: _middle,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: l10n.devoteeMiddleName),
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
                decoration: InputDecoration(labelText: l10n.devoteeFirstNameGu),
              ),
              TextFormField(
                controller: _middleGu,
                decoration: InputDecoration(
                  labelText: l10n.devoteeMiddleNameGu,
                ),
              ),
              TextFormField(
                controller: _surnameGu,
                decoration: InputDecoration(labelText: l10n.devoteeSurnameGu),
              ),
              TextFormField(
                controller: _father,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: l10n.devoteeFather),
              ),
              _Heading(l10n.devoteeGender),
              SegmentedButton<String>(
                key: const Key('devotee-gender'),
                emptySelectionAllowed: true,
                segments: [
                  ButtonSegment(value: 'male', label: Text(l10n.genderMale)),
                  ButtonSegment(
                    value: 'female',
                    label: Text(l10n.genderFemale),
                  ),
                ],
                selected: {?_gender},
                onSelectionChanged: (s) => setState(() {
                  _gender = s.firstOrNull;
                  _genderMissing = false;
                }),
              ),
              if (_genderMissing)
                Text(
                  l10n.fieldRequired,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              _Heading(l10n.devoteeOverview),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.devoteeDob),
                subtitle: Text(_dob == null ? l10n.notSet : date.format(_dob!)),
                trailing: _dob == null
                    ? const Icon(Icons.calendar_today_outlined)
                    : IconButton(
                        tooltip: l10n.clear,
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _dob = null),
                      ),
                onTap: () async {
                  final d = await _pickDate(_dob);
                  if (d != null) setState(() => _dob = d);
                },
              ),
              if (_dob != null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _dobApprox,
                  title: Text(l10n.devoteeDobApproximate),
                  onChanged: (v) => setState(() => _dobApprox = v!),
                ),
              DropdownButtonFormField<String>(
                initialValue: _blood,
                decoration: InputDecoration(labelText: l10n.devoteeBloodGroup),
                items: [
                  DropdownMenuItem(child: Text(l10n.notSet)),
                  for (final g in bloodGroups)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => setState(() => _blood = v),
              ),
              TextFormField(
                controller: _education,
                decoration: InputDecoration(labelText: l10n.devoteeEducation),
              ),
              TextFormField(
                controller: _occupation,
                decoration: InputDecoration(labelText: l10n.devoteeOccupation),
              ),
              _Heading(l10n.devoteeContacts),
              for (final r in _contacts) _contactEditor(l10n, r),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('contact-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.devoteeContactAdd),
                  onPressed: () => setState(
                    () => _contacts.add(
                      _ContactRow(primary: !_contacts.any((r) => r.primary)),
                    ),
                  ),
                ),
              ),
              if (_isNew) ...[
                _Heading(l10n.devoteeBranch),
                _branchPicker(l10n),
              ],
              if (_canAddFamily) ...[
                _Heading(l10n.devoteeFamilyTitle),
                RelativesEditor(
                  entry: _family,
                  gender: _gender,
                  fatherName: _father,
                ),
              ],
              _Heading(l10n.devoteeJoining),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.devoteeJoinedOn),
                subtitle: Text(
                  _joinedOn == null ? l10n.notSet : date.format(_joinedOn!),
                ),
                trailing: _joinedOn == null
                    ? const Icon(Icons.calendar_today_outlined)
                    : IconButton(
                        tooltip: l10n.clear,
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _joinedOn = null),
                      ),
                onTap: () async {
                  final d = await _pickDate(_joinedOn);
                  if (d != null) setState(() => _joinedOn = d);
                },
              ),
              if (_joinedThroughId != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.devoteeJoinedThrough),
                  subtitle: Text(_joinedThroughName ?? ''),
                  trailing: IconButton(
                    tooltip: l10n.clear,
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      _joinedThroughId = null;
                      _joinedThroughName = null;
                    }),
                  ),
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
              _Heading(l10n.devoteeLanguages),
              _languagePicker(),
              _Heading(l10n.devoteeVehicles),
              for (final t in VehicleType.values) _vehicleRow(l10n, t),
              _Heading(l10n.devoteeNotes),
              TextFormField(
                controller: _notes,
                maxLines: 4,
                decoration: InputDecoration(labelText: l10n.devoteeNotes),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _contactEditor(AppLocalizations l10n, _ContactRow r) {
    final index = _contacts.indexOf(r);
    final mobile = r.type == ContactType.mobile;
    return Card(
      key: ObjectKey(r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.md,
          AppSpace.sm,
          AppSpace.xs,
          AppSpace.sm,
        ),
        child: Column(
          children: [
            Row(
              children: [
                DropdownButton<ContactType>(
                  value: r.type,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final t in ContactType.values)
                      DropdownMenuItem(
                        value: t,
                        child: Text(contactTypeLabel(l10n, t)),
                      ),
                  ],
                  onChanged: (t) => setState(() {
                    r.type = t!;
                    if (t != ContactType.mobile) {
                      r.whatsapp = false;
                      r.primary = false;
                    }
                  }),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: Key('contact-value-$index'),
                    controller: r.controller,
                    keyboardType: r.type.isPhone
                        ? TextInputType.phone
                        : TextInputType.emailAddress,
                    decoration: InputDecoration(
                      hintText: r.type.isPhone ? '98765 43210' : null,
                    ),
                    validator: (_) => _contactError(r),
                  ),
                ),
                IconButton(
                  tooltip: l10n.remove,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _contacts.remove(r);
                    r.controller.dispose();
                  }),
                ),
              ],
            ),
            if (mobile)
              // Wraps on a narrow phone or with large text.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Checkbox(
                    key: Key('contact-whatsapp-$index'),
                    value: r.whatsapp,
                    onChanged: (v) => setState(() => r.whatsapp = v!),
                  ),
                  Text(l10n.devoteeContactWhatsapp),
                  const SizedBox(width: 12),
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
              onSelected: (v) => setState(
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
              : () => setState(() => _vehicles[t] = count - 1),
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
              : () => setState(() => _vehicles[t] = count + 1),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    // The column adds a field gap on each side; this makes the gap above a
    // new group twice the gap between its fields.
    padding: const EdgeInsets.only(top: AppSpace.section - AppSpace.field),
    child: Text(text, style: AppTheme.sectionStyle(context)),
  );
}
