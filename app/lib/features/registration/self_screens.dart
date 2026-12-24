import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../core/geo/geo_models.dart';
import '../../core/requests/request_models.dart';
import '../../core/requests/request_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../addresses/address_labels.dart';
import '../devotees/devotee_labels.dart';
import '../geography/geo_widgets.dart';
import 'registration_screens.dart';
import 'request_labels.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../core/devotee/devotee_models.dart';
import '../../shared/register_number.dart';

/// Home for a devotee: their own record (without staff notes) and the
/// requests they sent (REG-05).
class DevoteeHome extends ConsumerWidget {
  const DevoteeHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final theme = Theme.of(context);
    final canAsk = ref
        .watch(permissionsProvider)
        .has(Permission.selfRequestChange);
    final profile = ref.watch(myProfileProvider);
    final requests = ref.watch(myRequestsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.selfMyDetails, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        AsyncView(
          value: profile,
          onRetry: () => ref.invalidate(myProfileProvider),
          builder: (p) {
            final home = p.home;
            final branch = p.devotee['branch'] as Map<String, dynamic>?;
            final contacts = [
              for (final c in p.devotee['contacts'] as List? ?? const [])
                c as Map<String, dynamic>,
            ];
            final name = localName(p.fullName, p.fullNameGu, lang);
            return Card(
              key: const Key('self-card'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.md,
                  children: [
                    Row(
                      children: [
                        PersonAvatar(name: name, radius: 28),
                        const SizedBox(width: AppSpace.page),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: theme.textTheme.titleLarge),
                              if (p.devoteeCode != null)
                                RegisterLine(code: p.devoteeCode!),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (branch != null)
                      _Line(
                        Icons.account_tree_outlined,
                        localName(
                          branch['name'] as String,
                          branch['name_gu'] as String?,
                          lang,
                        ),
                      ),
                    for (final c in contacts)
                      _Line(
                        c['type'] == 'email'
                            ? Icons.mail_outline
                            : Icons.phone_outlined,
                        formatPhone(c['value'] as String),
                      ),
                    _Line(
                      Icons.home_outlined,
                      home == null
                          ? l10n.selfNoHome
                          : requestValueText(l10n, home, lang),
                      key: const Key('self-home'),
                    ),
                    for (final f in p.families)
                      _Line(
                        Icons.family_restroom_outlined,
                        '${f.label(lang)} (${f.code})',
                      ),
                    if (canAsk)
                      FilledButton.tonal(
                        key: const Key('self-request-change'),
                        onPressed: () => context.go('/home/request-change'),
                        child: Text(l10n.selfRequestChange),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpace.lg),
        Text(l10n.selfMyRequests, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpace.sm),
        AsyncView(
          value: requests,
          onRetry: () => ref.invalidate(myRequestsProvider),
          builder: (list) => list.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(l10n.selfNoRequests),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.md,
                  children: [
                    for (final r in list)
                      _SentRequestTile(request: r, canAsk: canAsk),
                  ],
                ),
        ),
      ],
    );
  }
}

/// An icon and a line of text in the devotee's own card.
class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, {super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: AppSpace.md),
      Expanded(child: Text(text)),
    ],
  );
}

class _SentRequestTile extends ConsumerWidget {
  const _SentRequestTile({required this.request, required this.canAsk});

  final SentRequest request;
  final bool canAsk;

  Future<void> _withdraw(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirmWithdraw(context, l10n.requestWithdrawConfirm) ||
        !context.mounted) {
      return;
    }
    try {
      await ref.read(requestRepositoryProvider).withdrawChange(request.id);
      ref
        ..invalidate(myRequestsProvider)
        ..invalidate(myFamilyProvider);
      if (context.mounted) showMessage(context, l10n.requestWithdrawn);
    } on Object catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final r = request;
    final summary = r.type == RequestType.familyLink
        ? '${r.relationship?.label(lang) ?? ''}: ${r.proposed['relative_name'] ?? ''}'
        : (r.proposed.keys.where((k) => k != 'note').toList()..sort())
              .map((k) => requestFieldLabel(l10n, k))
              .join(', ');
    return Card(
      key: Key('my-request-${r.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    requestTypeLabel(l10n, r.type),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                RequestStatusChip(r.status),
              ],
            ),
            Text(summary),
            Text(
              l10n.requestSentOn(dateFormatOf(context).format(r.submittedAt)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (r.reviewNote != null) Text(l10n.regOfficeNote(r.reviewNote!)),
            if (canAsk && r.status.isOpen)
              Wrap(
                spacing: 8,
                children: [
                  if (r.status == RequestStatus.needsCorrection &&
                      r.type == RequestType.profileUpdate)
                    TextButton(
                      key: Key('my-request-fix-${r.id}'),
                      onPressed: () =>
                          context.go('/home/request-change?fix=${r.id}'),
                      child: Text(l10n.requestFix),
                    ),
                  TextButton(
                    key: Key('my-request-withdraw-${r.id}'),
                    onPressed: () => _withdraw(context, ref),
                    child: Text(l10n.regWithdraw),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Asking for a change to the devotee's own record. Only fields that differ
/// from the record are sent. With [fixRequestId] it sends a correction of a
/// request the office sent back.
class ChangeRequestFormScreen extends ConsumerWidget {
  const ChangeRequestFormScreen({this.fixRequestId, super.key});

  final String? fixRequestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(myProfileProvider);
    final requests = ref.watch(myRequestsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.changeTitle)),
      body: AsyncView(
        value: profile,
        onRetry: () => ref.invalidate(myProfileProvider),
        builder: (p) {
          final fix = fixRequestId == null
              ? null
              : requests.value?.where((r) => r.id == fixRequestId).firstOrNull;
          if (fixRequestId != null && fix == null && requests.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          return _ChangeForm(profile: p, fix: fix);
        },
      ),
    );
  }
}

class _ChangeForm extends ConsumerStatefulWidget {
  const _ChangeForm({required this.profile, this.fix});

  final MyProfile profile;
  final SentRequest? fix;

  @override
  ConsumerState<_ChangeForm> createState() => _ChangeFormState();
}

class _ChangeFormState extends ConsumerState<_ChangeForm> {
  static const _textFields = ['father_name', 'education', 'occupation'];
  final _controllers = <String, TextEditingController>{};
  late final TextEditingController _mobile;
  late final TextEditingController _email;
  final _address = TextEditingController();
  final _landmark = TextEditingController();
  final _pin = TextEditingController();
  final _note = TextEditingController();
  late final List<Map<String, dynamic>> _contacts;
  bool _moved = false;
  String? _placeId;
  String? _placeName;
  HouseOwnership? _ownership;
  bool _busy = false;
  String? _error;
  final _form = GlobalKey<FormState>();
  bool _unsaved = false;

  void _change(VoidCallback change) => setState(() {
    change();
    _unsaved = true;
  });

  Map<String, dynamic> get _devotee => widget.profile.devotee;

  String? _current(String type, {bool primary = false}) =>
      _contacts
              .where(
                (c) =>
                    c['type'] == type && (!primary || c['is_primary'] == true),
              )
              .firstOrNull?['value']
          as String?;

  @override
  void initState() {
    super.initState();
    final fix = widget.fix?.proposed ?? const <String, dynamic>{};
    _contacts = [
      for (final c in _devotee['contacts'] as List? ?? const [])
        c as Map<String, dynamic>,
    ];
    for (final f in _textFields) {
      _controllers[f] = TextEditingController(
        text: (fix[f] ?? _devotee[f]) as String? ?? '',
      );
    }
    final fixContacts = fix['contacts'] as List?;
    String? fixed(String type) =>
        fixContacts
                ?.cast<Map<String, dynamic>>()
                .where((c) => c['type'] == type)
                .firstOrNull?['value']
            as String?;
    _mobile = TextEditingController(
      text: formatPhone(
        fixed('mobile') ??
            _current('mobile', primary: true) ??
            _current('mobile') ??
            '',
      ),
    );
    _email = TextEditingController(
      text: fixed('email') ?? _current('email') ?? '',
    );
    final home = fix['home_address'] as Map<String, dynamic>?;
    if (home != null) {
      _moved = true;
      _placeId = home['geo_unit_id'] as String?;
      _placeName = widget.fix?.place;
      _ownership = HouseOwnership.fromCode(home['house_ownership'] as String?);
      _address.text = home['full_address'] as String? ?? '';
      _landmark.text = home['landmark'] as String? ?? '';
      _pin.text = home['postal_code'] as String? ?? '';
    }
    _note.text = fix['note'] as String? ?? '';
  }

  @override
  void dispose() {
    for (final c in [
      ..._controllers.values,
      _mobile,
      _email,
      _address,
      _landmark,
      _pin,
      _note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The changes to send, or null when nothing differs from the record.
  Map<String, dynamic>? _changes() {
    final changes = <String, dynamic>{};
    for (final f in _textFields) {
      final now = (_devotee[f] as String? ?? '').trim();
      final asked = _controllers[f]!.text.trim();
      if (asked != now) changes[f] = asked;
    }
    // Shown with spaces, sent the way it is stored.
    final typed = _mobile.text.trim();
    final mobile = normalizePhone(typed) ?? typed;
    final email = _email.text.trim();
    final nowMobile = _current('mobile', primary: true) ?? _current('mobile');
    final nowEmail = _current('email');
    if (mobile != (nowMobile ?? '') || email != (nowEmail ?? '')) {
      // The whole new list: other numbers stay, the main mobile and the
      // email are replaced.
      changes['contacts'] = [
        if (mobile.isNotEmpty)
          {
            'type': 'mobile',
            'value': mobile,
            'is_primary': true,
            if (mobile == nowMobile &&
                _contacts.any(
                  (c) => c['value'] == nowMobile && c['is_whatsapp'] == true,
                ))
              'is_whatsapp': true,
          },
        for (final c in _contacts)
          if (c['value'] != nowMobile && c['value'] != nowEmail)
            {
              'type': c['type'],
              'value': c['value'],
              'is_whatsapp': c['is_whatsapp'] ?? false,
            },
        if (email.isNotEmpty) {'type': 'email', 'value': email},
      ];
    }
    if (_moved) {
      changes['home_address'] = {
        'geo_unit_id': _placeId,
        'house_ownership': _ownership?.code,
        if (_address.text.trim().isNotEmpty)
          'full_address': _address.text.trim(),
        if (_landmark.text.trim().isNotEmpty) 'landmark': _landmark.text.trim(),
        if (_pin.text.trim().isNotEmpty) 'postal_code': _pin.text.trim(),
      };
    }
    if (changes.isEmpty) return null;
    if (_note.text.trim().isNotEmpty) changes['note'] = _note.text.trim();
    return changes;
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      setState(() => _error = l10n.devoteeFixErrors);
      showFirstInvalid(invalid);
      return;
    }
    if (_moved && _placeId == null) {
      setState(() => _error = l10n.addressPlaceRequired);
      return;
    }
    if (_moved && _ownership == null) {
      setState(() => _error = l10n.addressOwnershipRequired);
      return;
    }
    final changes = _changes();
    if (changes == null) {
      setState(() => _error = l10n.changeNothing);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(requestRepositoryProvider);
      if (widget.fix != null) {
        await repo.resubmitChange(widget.fix!.id, changes);
      } else {
        await repo.submitChange(RequestType.profileUpdate, changes);
      }
      ref.invalidate(myRequestsProvider);
      if (!mounted) return;
      _unsaved = false;
      showMessage(context, l10n.regSent);
      context.go('/home');
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPlace() async {
    final l10n = AppLocalizations.of(context);
    final hit = await showGeoPicker(context, title: l10n.addressPickPlace);
    if (hit != null && mounted) {
      _change(() {
        _placeId = hit.id;
        _placeName = localName(
          hit.fullName,
          hit.fullNameGu,
          languageOf(context),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget field(
      String key,
      TextEditingController c,
      String label, {
      TextInputType? keyboard,
      int maxLines = 1,
      String? Function(String text)? check,
    }) => TextFormField(
      key: Key(key),
      controller: c,
      keyboardType: keyboard,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label),
      validator: (v) {
        final text = (v ?? '').trim();
        return text.isEmpty ? null : check?.call(text);
      },
    );
    return UnsavedGuard(
      unsaved: _unsaved && !_busy,
      child: Column(
        children: [
          Expanded(
            child: Form(
              key: _form,
              onChanged: () {
                if (!_unsaved) setState(() => _unsaved = true);
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.field,
                    children: [
                      if (widget.fix?.reviewNote != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              l10n.regOfficeNote(widget.fix!.reviewNote!),
                            ),
                          ),
                        ),
                      Text(l10n.changeHelp),
                      for (final f in _textFields)
                        field(
                          'change-$f',
                          _controllers[f]!,
                          requestFieldLabel(l10n, f),
                        ),
                      field(
                        'change-mobile',
                        _mobile,
                        l10n.contactMobile,
                        keyboard: TextInputType.phone,
                        check: (v) => normalizePhone(v) == null
                            ? l10n.devoteePhoneInvalid
                            : null,
                      ),
                      field(
                        'change-email',
                        _email,
                        l10n.regEmailOptional,
                        keyboard: TextInputType.emailAddress,
                        check: (v) =>
                            isValidEmail(v) ? null : l10n.errorInvalidEmail,
                      ),
                      SwitchListTile(
                        key: const Key('change-moved'),
                        contentPadding: EdgeInsets.zero,
                        value: _moved,
                        onChanged: (v) => _change(() => _moved = v),
                        title: Text(l10n.changeNewHome),
                      ),
                      if (_moved) ...[
                        PickerField(
                          key: const Key('change-place'),
                          label: l10n.addressPlace,
                          value: _placeId == null
                              ? null
                              : _placeName ?? l10n.addressPlace,
                          emptyText: l10n.addressPickPlace,
                          icon: Icons.search,
                          onTap: _pickPlace,
                        ),
                        DropdownButtonFormField<HouseOwnership>(
                          key: const Key('change-ownership'),
                          initialValue: _ownership,
                          decoration: InputDecoration(
                            labelText: l10n.addressOwnership,
                          ),
                          items: [
                            for (final o in HouseOwnership.values)
                              DropdownMenuItem(
                                value: o,
                                child: Text(ownershipLabel(l10n, o)),
                              ),
                          ],
                          onChanged: (o) => _change(() => _ownership = o),
                        ),
                        field(
                          'change-address',
                          _address,
                          l10n.addressFull,
                          maxLines: 2,
                        ),
                        field(
                          'change-landmark',
                          _landmark,
                          l10n.addressLandmark,
                        ),
                        field(
                          'change-pin',
                          _pin,
                          l10n.addressPostalCode,
                          keyboard: TextInputType.number,
                          check: (v) => isValidPostalCode(v)
                              ? null
                              : l10n.addressPostalCodeInvalid,
                        ),
                      ],
                      field('change-note', _note, l10n.changeNote, maxLines: 2),
                    ],
                  ),
                ],
              ),
            ),
          ),
          FormActionBar(
            buttonKey: const Key('change-submit'),
            label: l10n.changeSend,
            busy: _busy,
            error: _error,
            errorKey: const Key('change-error'),
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

/// My Family tab for devotees: relatives linked by verified relationships
/// (BR-37), with no phone numbers, addresses or photos, and FAM-07 link
/// requests.
class MyFamilyScreen extends ConsumerWidget {
  const MyFamilyScreen({super.key});

  Future<void> _link(BuildContext context, WidgetRef ref) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => const _LinkDialog(),
    );
    if ((sent ?? false) && context.mounted) {
      ref
        ..invalidate(myFamilyProvider)
        ..invalidate(myRequestsProvider);
      showMessage(context, AppLocalizations.of(context).regSent);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final canAsk = ref
        .watch(permissionsProvider)
        .has(Permission.selfRequestChange);
    final family = ref.watch(myFamilyProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navMyFamily)),
      floatingActionButton: canAsk
          ? FloatingActionButton.extended(
              key: const Key('my-family-link'),
              onPressed: () => _link(context, ref),
              icon: const Icon(Icons.person_add_alt),
              label: Text(l10n.myFamilyLink),
            )
          : null,
      body: AsyncView(
        value: family,
        onRetry: () => ref.invalidate(myFamilyProvider),
        builder: (f) => ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            if (f.families.isNotEmpty)
              SectionCard(
                children: [
                  for (final g in f.families)
                    ListTile(
                      leading: const IconDisc(Icons.family_restroom_outlined),
                      title: Text(g.label(lang)),
                      subtitle: Text(g.code),
                    ),
                ],
              ),
            SectionCard(
              title: l10n.devoteeRelatives,
              children: [
                if (f.relatives.isEmpty)
                  EmptyRow(
                    l10n.myFamilyEmpty,
                    key: const Key('my-family-empty'),
                  ),
                for (final r in f.relatives)
                  ListTile(
                    key: Key('relative-${r.id}'),
                    leading: PersonAvatar(
                      name: localName(r.fullName, r.fullNameGu, lang),
                      deceased: r.isDeceased,
                    ),
                    title: Text(localName(r.fullName, r.fullNameGu, lang)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            r.relationship.label(lang),
                            ?genderLabel(l10n, r.gender),
                            if (r.age != null) l10n.devoteeAgeYears(r.age!),
                          ].join(', '),
                        ),
                        if (r.branchName != null)
                          Text(localName(r.branchName!, r.branchNameGu, lang)),
                        PillRow([
                          if (r.isDeceased) StatusPill(l10n.devoteeDeceased),
                        ]),
                      ],
                    ),
                  ),
                for (final p in f.pendingLinks)
                  ListTile(
                    key: Key('pending-link-${p.id}'),
                    leading: const IconDisc(Icons.hourglass_empty),
                    title: Text(p.proposed['relative_name'] as String? ?? ''),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.relationship?.label(lang) ?? ''),
                        PillRow([
                          StatusPill(
                            p.status == RequestStatus.needsCorrection
                                ? l10n.requestStatusCorrection
                                : l10n.myFamilyWaiting,
                            tone: PillTone.warning,
                          ),
                        ]),
                      ],
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.myFamilyHelp,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkDialog extends ConsumerStatefulWidget {
  const _LinkDialog();

  @override
  ConsumerState<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends ConsumerState<_LinkDialog> {
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  String? _typeId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    if (_typeId == null) {
      setState(() => _error = l10n.linkRelationRequired);
      return;
    }
    if (_name.text.trim().isEmpty) {
      setState(() => _error = l10n.fieldRequired);
      return;
    }
    final mobile = _mobile.text.trim();
    if (mobile.isNotEmpty && normalizePhone(mobile) == null) {
      setState(() => _error = l10n.devoteePhoneInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(requestRepositoryProvider).submitChange(
        RequestType.familyLink,
        {
          'relationship_type_id': _typeId,
          'relative_name': _name.text.trim(),
          if (_mobile.text.trim().isNotEmpty)
            'relative_mobile': _mobile.text.trim(),
        },
      );
      if (mounted) Navigator.pop(context, true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final types =
        ref.watch(relationshipTypesProvider(false)).value ??
        const <RelationshipType>[];
    return AlertDialog(
      title: Text(l10n.myFamilyLink),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              key: const Key('link-type'),
              initialValue: _typeId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.linkRelation),
              items: [
                for (final t in types)
                  DropdownMenuItem(value: t.id, child: Text(t.label(lang))),
              ],
              onChanged: (v) => setState(() => _typeId = v),
            ),
            TextField(
              key: const Key('link-name'),
              controller: _name,
              decoration: InputDecoration(labelText: l10n.linkName),
            ),
            TextField(
              key: const Key('link-mobile'),
              controller: _mobile,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: l10n.linkMobile),
            ),
            if (_error != null)
              FormError(_error!, key: const Key('link-error')),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('link-send'),
          onPressed: _busy ? null : _send,
          child: Text(l10n.changeSend),
        ),
      ],
    );
  }
}
