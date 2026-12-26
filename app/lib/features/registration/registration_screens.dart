import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/geo/geo_models.dart';
import '../../core/requests/request_models.dart';
import '../../core/requests/request_providers.dart';
import '../../core/requests/supabase_request_repository.dart';
import '../../core/settings/settings_models.dart';
import '../../core/settings/settings_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../addresses/address_labels.dart';
import '../geography/geo_widgets.dart';
import 'request_labels.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../core/devotee/devotee_models.dart';
import '../../shared/layout.dart';

/// Home for someone signed in who is not a devotee or staff member yet:
/// Asks before something already sent is withdrawn.
Future<bool> confirmWithdraw(BuildContext context, String question) async {
  final l10n = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(question),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('reg-withdraw-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.regWithdraw),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// the registration status (REG-02), or the way to start one.
class RegistrationHome extends ConsumerWidget {
  const RegistrationHome({super.key});

  Future<void> _withdraw(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirmWithdraw(context, l10n.regWithdrawConfirm) ||
        !context.mounted) {
      return;
    }
    try {
      await ref.read(requestRepositoryProvider).withdrawRegistration();
      ref.invalidate(myRegistrationProvider);
      if (context.mounted) showMessage(context, l10n.regWithdrawn);
    } on Object catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final value = ref.watch(myRegistrationProvider);
    return AsyncView(
      value: value,
      onRetry: () => ref.invalidate(myRegistrationProvider),
      builder: (reg) {
        final theme = Theme.of(context);
        final children = <Widget>[];
        if (reg == null) {
          children.addAll([
            Text(l10n.regIntroTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l10n.regIntroBody),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('reg-start'),
              onPressed: () => context.go('/home/register'),
              child: Text(l10n.regStart),
            ),
          ]);
        } else {
          final (title, body) = switch (reg.status) {
            RequestStatus.pending => (
              l10n.regStatusPending,
              l10n.regStatusPendingBody,
            ),
            RequestStatus.needsCorrection => (l10n.regStatusCorrection, null),
            RequestStatus.rejected => (l10n.regStatusRejected, null),
            RequestStatus.withdrawn => (l10n.regStatusWithdrawn, null),
            RequestStatus.approved => (l10n.regStatusApproved, null),
          };
          children.addAll([
            Text(
              title,
              key: const Key('reg-status'),
              style: theme.textTheme.titleMedium,
            ),
            if (body != null) ...[const SizedBox(height: 8), Text(body)],
            if (reg.reviewNote != null &&
                reg.status != RequestStatus.approved) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.regOfficeNote(reg.reviewNote!),
                    key: const Key('reg-note'),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (reg.status.isOpen)
                  FilledButton(
                    key: const Key('reg-edit'),
                    onPressed: () => context.go('/home/register'),
                    child: Text(
                      reg.status == RequestStatus.needsCorrection
                          ? l10n.regEdit
                          : l10n.regEditPending,
                    ),
                  ),
                if (reg.status == RequestStatus.rejected ||
                    reg.status == RequestStatus.withdrawn)
                  FilledButton(
                    key: const Key('reg-new'),
                    onPressed: () => context.go('/home/register'),
                    child: Text(l10n.regNew),
                  ),
                if (reg.status.isOpen)
                  OutlinedButton(
                    key: const Key('reg-withdraw'),
                    onPressed: () => _withdraw(context, ref),
                    child: Text(l10n.regWithdraw),
                  ),
                OutlinedButton(
                  key: const Key('reg-check'),
                  onPressed: () {
                    ref
                      ..invalidate(myRegistrationProvider)
                      ..invalidate(profileProvider);
                  },
                  child: Text(l10n.regCheckAgain),
                ),
              ],
            ),
          ]);
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        );
      },
    );
  }
}

/// REG-01: the registration form. Opens filled in when a registration is
/// waiting or was sent back for a correction.
class RegistrationFormScreen extends ConsumerWidget {
  const RegistrationFormScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final value = ref.watch(myRegistrationProvider);
    return PageScaffold(
      title: l10n.regFormTitle,
      maxWidth: PageSize.form,
      body: AsyncView<SentRequest?>(
        value: value.whenData((r) => r),
        onRetry: () => ref.invalidate(myRegistrationProvider),
        builder: (reg) => AsyncView<AppSettings>(
          value: ref.watch(appSettingsProvider),
          onRetry: () => ref.invalidate(appSettingsProvider),
          builder: (settings) => !settings.registrationOpen
              ? EmptyState(
                  key: const Key('reg-closed'),
                  icon: Icons.event_busy_outlined,
                  text: l10n.regClosed,
                )
              : _RegistrationForm(
                  consent: settings.consent,
                  start: reg != null && reg.status.isOpen ? reg : null,
                ),
        ),
      ),
    );
  }
}

class _RegistrationForm extends ConsumerStatefulWidget {
  const _RegistrationForm({required this.consent, this.start});

  /// The consent text in force; the applicant agrees to this version.
  final ConsentText? consent;
  final SentRequest? start;

  @override
  ConsumerState<_RegistrationForm> createState() => _RegistrationFormState();
}

class _RegistrationFormState extends ConsumerState<_RegistrationForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _first;
  late final TextEditingController _middle;
  late final TextEditingController _surname;
  late final TextEditingController _father;
  late final TextEditingController _mobile;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _landmark;
  late final TextEditingController _pin;
  late final TextEditingController _familyNote;
  String? _gender;
  DateTime? _dob;
  String? _placeId;
  String? _placeName;
  HouseOwnership? _ownership;
  String? _branchId;
  bool _consent = false;
  bool _busy = false;
  String? _error;

  /// The form has been sent with something missing, so say what beside it.
  bool _showMissing = false;
  final _genderField = GlobalKey();
  final _homeField = GlobalKey();
  bool _unsaved = false;

  void _change(VoidCallback change) => setState(() {
    change();
    _unsaved = true;
  });

  @override
  void initState() {
    super.initState();
    final p = widget.start?.proposed ?? const <String, dynamic>{};
    final address = p['address'] as Map<String, dynamic>? ?? const {};
    final contacts = [
      for (final c in p['contacts'] as List? ?? const [])
        c as Map<String, dynamic>,
    ];
    String? contact(String type) =>
        contacts.where((c) => c['type'] == type).firstOrNull?['value']
            as String?;
    TextEditingController text(Object? v) =>
        TextEditingController(text: v as String? ?? '');
    _first = text(p['first_name']);
    _middle = text(p['middle_name']);
    _surname = text(p['surname']);
    _father = text(p['father_name']);
    _mobile = text(contact('mobile'));
    _email = text(contact('email'));
    _address = text(address['full_address']);
    _landmark = text(address['landmark']);
    _pin = text(address['postal_code']);
    _familyNote = text(p['family_note']);
    _gender = p['gender'] as String?;
    _dob = DateTime.tryParse(p['date_of_birth'] as String? ?? '');
    _placeId = widget.start?.geoUnitId;
    _placeName = widget.start?.place;
    _ownership = HouseOwnership.fromCode(address['house_ownership'] as String?);
    _branchId = widget.start?.branchId;
  }

  @override
  void dispose() {
    for (final c in [
      _first,
      _middle,
      _surname,
      _father,
      _mobile,
      _email,
      _address,
      _landmark,
      _pin,
      _familyNote,
    ]) {
      c.dispose();
    }
    super.dispose();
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

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final invalid = _form.currentState!.validateGranularly();
    final missing =
        invalid.isNotEmpty ||
        _gender == null ||
        _placeId == null ||
        _ownership == null;
    setState(() {
      _showMissing = true;
      _error = missing
          ? l10n.devoteeFixErrors
          : _consent
          ? null
          : l10n.regConsentRequired;
    });
    if (invalid.isNotEmpty) {
      showFirstInvalid(invalid);
    } else if (_gender == null) {
      showField(_genderField.currentContext!);
    } else if (missing) {
      showField(_homeField.currentContext!);
    }
    if (_error != null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(requestRepositoryProvider)
          .submitRegistration(
            RegistrationInput(
              firstName: _first.text,
              middleName: _middle.text,
              surname: _surname.text,
              gender: _gender!,
              fatherName: _father.text,
              dateOfBirth: _dob,
              mobile: _mobile.text,
              email: _email.text,
              geoUnitId: _placeId!,
              ownership: _ownership!.code,
              fullAddress: _address.text,
              landmark: _landmark.text,
              postalCode: _pin.text,
              branchId: _branchId,
              familyNote: _familyNote.text,
              consentVersion: widget.consent?.version ?? consentVersion,
            ),
          );
      ref.invalidate(myRegistrationProvider);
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final theme = Theme.of(context);
    final branches = ref.watch(registrationBranchesProvider).value ?? const [];
    Widget field(
      String key,
      TextEditingController c,
      String label, {
      bool needed = false,
      TextInputType? keyboard,
      String? hint,
      int maxLines = 1,
      TextCapitalization capitals = TextCapitalization.none,
      String? Function(String text)? check,
    }) => TextFormField(
      key: Key(key),
      controller: c,
      keyboardType: keyboard,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label, hintText: hint),
      textCapitalization: capitals,
      validator: (v) {
        final text = (v ?? '').trim();
        if (text.isEmpty) return needed ? l10n.fieldRequired : null;
        return check?.call(text);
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
                  FormGroups(
                    groups: [
                      if (widget.start?.reviewNote != null)
                        FormGroup(null, [
                          FullWidth(
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  l10n.regOfficeNote(widget.start!.reviewNote!),
                                ),
                              ),
                            ),
                          ),
                        ]),
                      FormGroup(l10n.regPersonal, [
                        field(
                          'reg-first',
                          _first,
                          l10n.devoteeFirstName,
                          needed: true,
                          capitals: TextCapitalization.words,
                        ),
                        field(
                          'reg-middle',
                          _middle,
                          l10n.devoteeMiddleName,
                          capitals: TextCapitalization.words,
                        ),
                        field(
                          'reg-surname',
                          _surname,
                          l10n.devoteeSurname,
                          needed: true,
                          capitals: TextCapitalization.words,
                        ),
                        field(
                          'reg-father',
                          _father,
                          l10n.devoteeFather,
                          capitals: TextCapitalization.words,
                        ),
                        Text(
                          l10n.devoteeGender,
                          key: _genderField,
                          style: theme.textTheme.bodySmall,
                        ),
                        SegmentedButton<String>(
                          key: const Key('reg-gender'),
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
                              _change(() => _gender = s.firstOrNull),
                        ),
                        if (_showMissing && _gender == null)
                          Text(
                            l10n.fieldRequired,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        DateField(
                          fieldKey: const Key('reg-dob'),
                          label: l10n.devoteeDob,
                          value: _dob,
                          emptyText: l10n.notSet,
                          initialDate: DateTime(1990),
                          onChanged: (d) => _change(() => _dob = d),
                        ),
                      ]),
                      FormGroup(l10n.regContact, [
                        field(
                          'reg-mobile',
                          _mobile,
                          l10n.contactMobile,
                          needed: true,
                          keyboard: TextInputType.phone,
                          check: (v) => normalizePhone(v) == null
                              ? l10n.devoteePhoneInvalid
                              : null,
                        ),
                        field(
                          'reg-email',
                          _email,
                          l10n.regEmailOptional,
                          keyboard: TextInputType.emailAddress,
                          check: (v) =>
                              isValidEmail(v) ? null : l10n.errorInvalidEmail,
                        ),
                      ]),
                      FormGroup(l10n.regHome, [
                        FullWidth(
                          key: _homeField,
                          child: Text(
                            l10n.regHomeHelp,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        PickerField(
                          key: const Key('reg-place'),
                          label: l10n.addressPlace,
                          value: _placeName,
                          emptyText: l10n.addressPickPlace,
                          icon: Icons.search,
                          errorText: _showMissing && _placeId == null
                              ? l10n.addressPlaceRequired
                              : null,
                          onTap: _pickPlace,
                        ),
                        DropdownButtonFormField<HouseOwnership>(
                          key: const Key('reg-ownership'),
                          initialValue: _ownership,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: l10n.addressOwnership,
                            errorText: _showMissing && _ownership == null
                                ? l10n.addressOwnershipRequired
                                : null,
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
                          'reg-address',
                          _address,
                          l10n.addressFull,
                          maxLines: 2,
                        ),
                        field('reg-landmark', _landmark, l10n.addressLandmark),
                        field(
                          'reg-pin',
                          _pin,
                          l10n.addressPostalCode,
                          keyboard: TextInputType.number,
                          check: (v) => isValidPostalCode(v)
                              ? null
                              : l10n.addressPostalCodeInvalid,
                        ),
                        DropdownButtonFormField<String?>(
                          key: const Key('reg-branch'),
                          initialValue: branches.any((b) => b.id == _branchId)
                              ? _branchId
                              : null,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: l10n.regBranch,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: null,
                              child: Text(l10n.regBranchUnknown),
                            ),
                            for (final b in branches)
                              DropdownMenuItem(
                                value: b.id,
                                child: Text(b.label(lang)),
                              ),
                          ],
                          onChanged: (v) => _change(() => _branchId = v),
                        ),
                        field(
                          'reg-family-note',
                          _familyNote,
                          l10n.regFamilyNote,
                          hint: l10n.regFamilyNoteHint,
                          maxLines: 2,
                        ),
                        FullWidth(
                          child: CheckboxListTile(
                            key: const Key('reg-consent'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _consent,
                            onChanged: (v) =>
                                _change(() => _consent = v ?? false),
                            title: Text(
                              widget.consent?.body(lang) ?? l10n.regConsent,
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ],
              ),
            ),
          ),
          FormActionBar(
            buttonKey: const Key('reg-submit'),
            label: l10n.regSubmit,
            busy: _busy,
            error: _error,
            errorKey: const Key('reg-error'),
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

/// A small coloured label for a request's status.
class RequestStatusChip extends StatelessWidget {
  const RequestStatusChip(this.status, {super.key});

  final RequestStatus status;

  @override
  Widget build(BuildContext context) => StatusPill(
    requestStatusLabel(AppLocalizations.of(context), status),
    tone: switch (status) {
      RequestStatus.pending => PillTone.accent,
      RequestStatus.needsCorrection => PillTone.warning,
      RequestStatus.approved => PillTone.success,
      RequestStatus.rejected => PillTone.error,
      RequestStatus.withdrawn => PillTone.neutral,
    },
  );
}
