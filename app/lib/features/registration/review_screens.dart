import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../core/requests/request_models.dart';
import '../../core/requests/request_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../addresses/address_labels.dart';
import '../../core/address/address_models.dart';
import '../devotees/devotee_labels.dart';
import '../families/family_widgets.dart';
import '../geography/geo_widgets.dart';
import 'registration_screens.dart';
import 'request_labels.dart';
import '../../shared/ui.dart';
import '../../app/theme.dart';
import '../../core/devotee/devotee_models.dart';
import '../../shared/register_number.dart';
import '../../core/geo/geo_models.dart';
import '../../shared/layout.dart';

const _listStatuses = [
  RequestStatus.pending,
  RequestStatus.needsCorrection,
  RequestStatus.approved,
  RequestStatus.rejected,
];

class _StatusChips extends StatelessWidget {
  const _StatusChips({required this.selected, required this.onSelected});

  final RequestStatus selected;
  final ValueChanged<RequestStatus> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            for (final s in _listStatuses)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: Key('review-status-${s.code}'),
                  label: Text(requestStatusLabel(l10n, s)),
                  selected: s == selected,
                  onSelected: (_) => onSelected(s),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// REG-03: registrations in the reviewer's areas.
class RegistrationListScreen extends ConsumerStatefulWidget {
  const RegistrationListScreen({super.key});

  @override
  ConsumerState<RegistrationListScreen> createState() =>
      _RegistrationListScreenState();
}

class _RegistrationListScreenState
    extends ConsumerState<RegistrationListScreen> {
  RequestStatus _status = RequestStatus.pending;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final list = ref.watch(registrationListProvider(_status));
    return PageScaffold(
      title: l10n.reviewRegistrationsTitle,
      body: Column(
        children: [
          _StatusChips(
            selected: _status,
            onSelected: (s) => setState(() => _status = s),
          ),
          Expanded(
            child: AsyncView(
              value: list,
              onRetry: () => ref.invalidate(registrationListProvider(_status)),
              builder: (rows) => rows.isEmpty
                  ? EmptyState(
                      icon: Icons.inbox_outlined,
                      text: l10n.reviewNone,
                    )
                  : RefreshIndicator(
                      onRefresh: () =>
                          ref.refresh(registrationListProvider(_status).future),
                      child: TileList(
                        children: [
                          for (final r in rows)
                            ListTile(
                              key: Key('registration-${r.id}'),
                              leading: PersonAvatar(name: r.fullName),
                              title: Text(r.fullName),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    [
                                      ?genderLabel(l10n, r.gender),
                                      if (r.age != null)
                                        l10n.devoteeAgeYears(r.age!),
                                      if (r.place != null)
                                        localName(r.place!, r.placeGu, lang),
                                    ].join(', '),
                                  ),
                                  if (r.branchName != null || r.mobile != null)
                                    Text(
                                      [
                                        ?r.branchName,
                                        if (r.mobile != null)
                                          formatPhone(r.mobile!),
                                      ].join(', '),
                                    ),
                                ],
                              ),
                              trailing: Text(
                                DateFormat.MMMd(lang).format(r.submittedAt),
                              ),
                              onTap: () =>
                                  context.go('/menu/registrations/${r.id}'),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short note for the applicant or devotee (correction or rejection).
Future<String?> _askNote(BuildContext context, String title) =>
    showDialog<String>(
      context: context,
      builder: (context) => _NoteDialog(title: title),
    );

/// Owns its text controller, so the controller lives as long as the dialog,
/// including its closing animation.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title});

  final String title;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('review-note'),
        controller: _text,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(
          labelText: l10n.reviewNoteForApplicant,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('review-note-send'),
          onPressed: () {
            if (_text.text.trim().isEmpty) {
              setState(() => _error = l10n.reviewNoteRequired);
              return;
            }
            Navigator.pop(context, _text.text.trim());
          },
          child: Text(widget.title),
        ),
      ],
    );
  }
}

Widget _matchTile(
  BuildContext context,
  MatchRow m, {
  Widget? leading,
  VoidCallback? onTap,
  bool showOpen = true,
}) {
  final l10n = AppLocalizations.of(context);
  final lang = languageOf(context);
  final details = [
    ?m.fatherName,
    ?genderLabel(l10n, m.gender),
    if (m.age != null) l10n.devoteeAgeYears(m.age!),
    if (m.mobile != null) formatPhone(m.mobile!),
  ].join(', ');
  return ListTile(
    key: Key('match-${m.id}'),
    leading: leading,
    onTap: onTap,
    title: Text(localName(m.fullName, m.fullNameGu, lang)),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RegisterLine(code: m.devoteeCode, details: m.branchName ?? ''),
        if (details.isNotEmpty) Text(details),
        PillRow([
          for (final r in m.reasons)
            StatusPill(matchReasonLabel(l10n, r), tone: PillTone.warning),
          if (m.hasSignIn) StatusPill(l10n.reviewHasSignIn),
        ]),
      ],
    ),
    trailing: showOpen
        ? IconButton(
            tooltip: l10n.reviewOpenRecord,
            icon: const Icon(Icons.open_in_new),
            onPressed: () => context.push('/devotees/${m.id}'),
          )
        : null,
  );
}

/// REG-04: one registration, with possible duplicates and the decision.
class RegistrationReviewScreen extends ConsumerWidget {
  const RegistrationReviewScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final value = ref.watch(registrationDetailProvider(id));
    return PageScaffold(
      title: l10n.regFormTitle,
      maxWidth: PageSize.form,
      body: AsyncView(
        value: value,
        onRetry: () => ref.invalidate(registrationDetailProvider(id)),
        builder: (d) => _RegistrationReview(detail: d),
      ),
    );
  }
}

class _RegistrationReview extends ConsumerStatefulWidget {
  const _RegistrationReview({required this.detail});

  final RegistrationDetail detail;

  @override
  ConsumerState<_RegistrationReview> createState() =>
      _RegistrationReviewState();
}

class _RegistrationReviewState extends ConsumerState<_RegistrationReview> {
  /// The record to link to, or null for a new record.
  String? _linkTo;
  String? _branchId;
  String? _relativeId;
  String? _relativeName;
  String? _relativeGender;
  String? _relationshipTypeId;
  bool _checked = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _branchId = widget.detail.request.branchId;
  }

  SentRequest get _r => widget.detail.request;

  void _done(String message) {
    ref
      ..invalidate(registrationDetailProvider(_r.id))
      ..invalidate(registrationListProvider)
      ..invalidate(reviewCountsProvider);
    showMessage(context, message);
    context.go('/menu/registrations');
  }

  Future<void> _approve() async {
    final l10n = AppLocalizations.of(context);
    String? error;
    if (!_checked) {
      error = l10n.reviewCheckFirst;
    } else if (_linkTo == null && _branchId == null) {
      error = l10n.devoteeBranchRequired;
    } else if (_relativeId != null && _relationshipTypeId == null) {
      error = l10n.linkRelationRequired;
    }
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(requestRepositoryProvider)
          .approveRegistration(
            _r.id,
            RegistrationApproval(
              linkDevoteeId: _linkTo,
              branchId: _linkTo == null ? _branchId : null,
              relativeId: _relativeId,
              relationshipTypeId: _relativeId == null
                  ? null
                  : _relationshipTypeId,
            ),
          );
      if (mounted) _done(l10n.reviewApproved);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _return(String action) async {
    final l10n = AppLocalizations.of(context);
    final note = await _askNote(
      context,
      action == 'correct' ? l10n.reviewCorrect : l10n.reviewReject,
    );
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(requestRepositoryProvider)
          .returnRegistration(_r.id, action: action, note: note);
      if (mounted) {
        _done(
          action == 'correct' ? l10n.reviewReturned : l10n.reviewRejectedDone,
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickRelative() async {
    final l10n = AppLocalizations.of(context);
    final picked = await pickDevotee(context, title: l10n.reviewRelative);
    if (picked != null && mounted) {
      setState(() {
        _relativeId = picked.id;
        _relativeName = picked.fullName;
        _relativeGender = picked.gender;
        // A wife is not a husband: choose again for a new person.
        _relationshipTypeId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final d = widget.detail;
    final p = _r.proposed;
    final address = p['address'] as Map<String, dynamic>? ?? const {};
    final ownership = HouseOwnership.fromCode(
      address['house_ownership'] as String?,
    );
    final contacts = [
      for (final c in p['contacts'] as List? ?? const [])
        formatPhone((c as Map<String, dynamic>)['value'] as String),
    ];
    final dob = DateTime.tryParse(p['date_of_birth'] as String? ?? '');
    final canApprove = d.canReview && _r.status == RequestStatus.pending;
    final branches = ref.watch(registrationBranchesProvider).value ?? const [];
    final types =
        ref.watch(relationshipTypesProvider(false)).value ??
        const <RelationshipType>[];

    final facts = <(String, String?)>[
      (l10n.devoteeGender, genderLabel(l10n, p['gender'] as String?)),
      (l10n.devoteeDob, dob == null ? null : dateFormatOf(context).format(dob)),
      (l10n.devoteeFather, p['father_name'] as String?),
      (l10n.devoteeContacts, contacts.join('\n')),
      (l10n.addressPlace, lang == 'gu' ? _r.placeGu ?? _r.place : _r.place),
      (
        l10n.addressOwnership,
        ownership == null ? null : ownershipLabel(l10n, ownership),
      ),
      (l10n.addressFull, address['full_address'] as String?),
      (l10n.addressLandmark, address['landmark'] as String?),
      (l10n.addressPostalCode, address['postal_code'] as String?),
      (l10n.regBranch, _r.branchName),
    ];
    final notes = [
      if (p['family_note'] != null)
        l10n.reviewApplicantNote(p['family_note'] as String),
      if (d.email != null) l10n.reviewEmail(d.email!),
      if (d.consentVersion != null) l10n.reviewConsent(d.consentVersion!),
      if (_r.reviewNote != null) l10n.regOfficeNote(_r.reviewNote!),
      if (d.reviewedByName != null) l10n.reviewReviewedBy(d.reviewedByName!),
    ];

    final body = ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _ReviewHeader(title: _r.fullName(), status: _r.status),
        SectionCard(
          children: [
            for (final (label, value) in facts)
              if (value != null && value.isNotEmpty)
                FactRow(label: label, value: value),
          ],
        ),
        if (notes.isNotEmpty) _ReviewNotes(notes),
        if (d.devoteeId != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: OutlinedButton.icon(
              key: const Key('review-open-devotee'),
              icon: const Icon(Icons.person_outline),
              onPressed: () => context.push('/devotees/${d.devoteeId}'),
              label: Text(l10n.reviewOpenRecord),
            ),
          ),
        SectionCard(
          title: l10n.reviewDuplicates,
          children: [
            if (d.outsideMatches > 0)
              Padding(
                padding: const EdgeInsets.all(12),
                child: FormError(
                  l10n.reviewOutside(d.outsideMatches),
                  key: const Key('review-outside'),
                ),
              ),
            if (d.matches.isEmpty) EmptyRow(l10n.reviewNoDuplicates),
            if (!canApprove)
              for (final m in d.matches) _matchTile(context, m)
            else
              RadioGroup<String>(
                groupValue: _linkTo ?? '',
                onChanged: (v) => setState(() => _linkTo = v == '' ? null : v),
                child: Column(
                  children: [
                    ListTile(
                      key: const Key('review-new-record'),
                      leading: const Radio<String>(value: ''),
                      title: Text(l10n.reviewNewRecord),
                      onTap: () => setState(() => _linkTo = null),
                    ),
                    for (final m in d.matches)
                      _matchTile(
                        context,
                        m,
                        leading: Radio<String>(
                          value: m.id,
                          enabled: !m.hasSignIn,
                        ),
                        onTap: m.hasSignIn
                            ? null
                            : () => setState(() => _linkTo = m.id),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (canApprove)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.field,
              children: [
                if (_linkTo == null)
                  DropdownButtonFormField<String>(
                    key: const Key('review-branch'),
                    initialValue: branches.any((b) => b.id == _branchId)
                        ? _branchId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.devoteeBranch),
                    items: [
                      for (final b in branches)
                        DropdownMenuItem(
                          value: b.id,
                          child: Text(b.label(lang)),
                        ),
                    ],
                    onChanged: (v) => setState(() => _branchId = v),
                  ),
                PickerField(
                  key: const Key('review-relative'),
                  label: l10n.reviewRelative,
                  value: _relativeName,
                  emptyText: l10n.reviewRelativeNone,
                  icon: Icons.person_search_outlined,
                  onTap: _pickRelative,
                  onClear: () => setState(() {
                    _relativeId = null;
                    _relativeName = null;
                    _relationshipTypeId = null;
                  }),
                ),
                if (_relativeId != null)
                  DropdownButtonFormField<String>(
                    key: const Key('review-relationship'),
                    initialValue: _relationshipTypeId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.reviewRelativeIs,
                    ),
                    items: [
                      for (final t in types)
                        if (t.fitsGender(_relativeGender))
                          DropdownMenuItem(
                            value: t.id,
                            child: Text(t.label(lang)),
                          ),
                    ],
                    onChanged: (v) => setState(() => _relationshipTypeId = v),
                  ),
                CheckboxListTile(
                  key: const Key('review-checked'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _checked,
                  onChanged: (v) => setState(() => _checked = v ?? false),
                  title: Text(l10n.reviewChecked),
                ),
              ],
            ),
          ),
      ],
    );
    if (!canApprove) return body;
    return Column(
      children: [
        Expanded(child: body),
        _DecisionBar(
          busy: _busy,
          error: _error,
          onApprove: _approve,
          onReturn: _return,
        ),
      ],
    );
  }
}

/// Who or what is being reviewed, and where it stands.
class _ReviewHeader extends StatelessWidget {
  const _ReviewHeader({required this.title, required this.status});

  final String title;
  final RequestStatus status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.sm,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        RequestStatusChip(status),
      ],
    ),
  );
}

class _ReviewNotes extends StatelessWidget {
  const _ReviewNotes(this.notes);

  final List<String> notes;

  @override
  Widget build(BuildContext context) => SectionCard(
    padding: const EdgeInsets.all(AppSpace.page),
    dividers: false,
    children: [
      for (final (i, n) in notes.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpace.sm),
          child: Text(n),
        ),
    ],
  );
}

/// The three decisions, kept in reach at the bottom: approve is the main
/// one, the two that send a note sit side by side under it.
class _DecisionBar extends StatelessWidget {
  const _DecisionBar({
    required this.busy,
    required this.error,
    required this.onApprove,
    required this.onReturn,
  });

  final bool busy;
  final String? error;
  final VoidCallback onApprove;
  final ValueChanged<String> onReturn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FormActionBar(
      buttonKey: const Key('review-approve'),
      label: l10n.reviewApprove,
      busy: busy,
      error: error,
      errorKey: const Key('review-error'),
      onPressed: onApprove,
      secondary: [
        OutlinedButton(
          key: const Key('review-correct'),
          onPressed: busy ? null : () => onReturn('correct'),
          child: Text(l10n.reviewCorrect, textAlign: TextAlign.center),
        ),
        OutlinedButton(
          key: const Key('review-reject'),
          onPressed: busy ? null : () => onReturn('reject'),
          child: Text(l10n.reviewReject, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// Change requests in the reviewer's areas.
class ChangeRequestListScreen extends ConsumerStatefulWidget {
  const ChangeRequestListScreen({super.key});

  @override
  ConsumerState<ChangeRequestListScreen> createState() =>
      _ChangeRequestListScreenState();
}

class _ChangeRequestListScreenState
    extends ConsumerState<ChangeRequestListScreen> {
  RequestStatus _status = RequestStatus.pending;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final list = ref.watch(changeRequestListProvider(_status));
    return PageScaffold(
      title: l10n.reviewChangesTitle,
      body: Column(
        children: [
          _StatusChips(
            selected: _status,
            onSelected: (s) => setState(() => _status = s),
          ),
          Expanded(
            child: AsyncView(
              value: list,
              onRetry: () => ref.invalidate(changeRequestListProvider(_status)),
              builder: (rows) => rows.isEmpty
                  ? EmptyState(
                      icon: Icons.inbox_outlined,
                      text: l10n.reviewNone,
                    )
                  : RefreshIndicator(
                      onRefresh: () => ref.refresh(
                        changeRequestListProvider(_status).future,
                      ),
                      child: TileList(
                        children: [
                          for (final r in rows)
                            ListTile(
                              key: Key('change-request-${r.id}'),
                              leading: PersonAvatar(
                                name: localName(r.fullName, r.fullNameGu, lang),
                              ),
                              title: Text(
                                localName(r.fullName, r.fullNameGu, lang),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(requestTypeLabel(l10n, r.type)),
                                  RegisterLine(
                                    code: r.devoteeCode,
                                    details: r.branchName ?? '',
                                  ),
                                ],
                              ),
                              trailing: Text(
                                DateFormat.MMMd(lang).format(r.submittedAt),
                              ),
                              onTap: () =>
                                  context.go('/menu/change-requests/${r.id}'),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// REG-06: one change request with the current and asked-for values, or a
/// family link with the people who may be the relative.
class ChangeRequestReviewScreen extends ConsumerWidget {
  const ChangeRequestReviewScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final value = ref.watch(changeRequestDetailProvider(id));
    return PageScaffold(
      title: l10n.reviewChangesTitle,
      maxWidth: PageSize.form,
      body: AsyncView(
        value: value,
        onRetry: () => ref.invalidate(changeRequestDetailProvider(id)),
        builder: (d) => _ChangeReview(detail: d),
      ),
    );
  }
}

class _ChangeReview extends ConsumerStatefulWidget {
  const _ChangeReview({required this.detail});

  final ChangeRequestDetail detail;

  @override
  ConsumerState<_ChangeReview> createState() => _ChangeReviewState();
}

class _ChangeReviewState extends ConsumerState<_ChangeReview> {
  String? _relativeId;
  String? _relativeName;
  bool _busy = false;
  String? _error;

  SentRequest get _r => widget.detail.request;

  void _done(String message) {
    ref
      ..invalidate(changeRequestDetailProvider(_r.id))
      ..invalidate(changeRequestListProvider)
      ..invalidate(reviewCountsProvider);
    showMessage(context, message);
    context.go('/menu/change-requests');
  }

  Future<void> _approve() async {
    final l10n = AppLocalizations.of(context);
    if (_r.type == RequestType.familyLink && _relativeId == null) {
      setState(() => _error = l10n.reviewPickRelative);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(requestRepositoryProvider)
          .approveChange(_r.id, relativeId: _relativeId);
      if (mounted) _done(l10n.reviewApproved);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _return(String action) async {
    final l10n = AppLocalizations.of(context);
    final note = await _askNote(
      context,
      action == 'correct' ? l10n.reviewCorrect : l10n.reviewReject,
    );
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(requestRepositoryProvider)
          .returnChange(_r.id, action: action, note: note);
      if (mounted) {
        _done(
          action == 'correct' ? l10n.reviewReturned : l10n.reviewRejectedDone,
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() async {
    final l10n = AppLocalizations.of(context);
    final picked = await pickDevotee(
      context,
      title: l10n.reviewWhoIsRelative,
      excludeId: widget.detail.devotee.id,
    );
    if (picked != null && mounted) {
      setState(() {
        _relativeId = picked.id;
        _relativeName = picked.fullName;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final theme = Theme.of(context);
    final d = widget.detail;
    final canDecide =
        d.canReview &&
        ref.watch(permissionsProvider).has(Permission.changeRequestReview);
    final note = _r.proposed['note'] as String?;
    final notes = [
      if (note != null) l10n.reviewApplicantNote(note),
      if (_r.reviewNote != null) l10n.regOfficeNote(_r.reviewNote!),
      if (d.reviewedByName != null) l10n.reviewReviewedBy(d.reviewedByName!),
    ];
    final mobile = _r.proposed['relative_mobile'] as String?;
    final body = ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _ReviewHeader(
          title: requestTypeLabel(l10n, _r.type),
          status: _r.status,
        ),
        SectionCard(children: [_matchTile(context, d.devotee)]),
        if (notes.isNotEmpty) _ReviewNotes(notes),
        if (_r.type == RequestType.profileUpdate)
          SectionCard(
            title: l10n.reviewChanges,
            children: [
              for (final c in d.changes)
                Padding(
                  key: Key('change-field-${c.field}'),
                  padding: const EdgeInsets.all(AppSpace.page),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.xs,
                    children: [
                      Text(
                        requestFieldLabel(l10n, c.field),
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        '${l10n.reviewOld}: ${requestValueText(l10n, c.oldValue, lang)}',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        '${l10n.reviewNew}: ${requestValueText(l10n, c.newValue, lang)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          )
        else ...[
          SectionCard(
            padding: const EdgeInsets.all(AppSpace.page),
            children: [
              Text(
                '${_r.relationship?.label(lang) ?? ''}: ${_r.proposed['relative_name'] ?? ''}'
                '${mobile == null ? '' : ', ${formatPhone(mobile)}'}',
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
          if (canDecide)
            RadioGroup<String>(
              groupValue: _relativeId,
              onChanged: (v) => setState(() {
                _relativeId = v;
                _relativeName = null;
              }),
              child: SectionCard(
                title: l10n.reviewWhoIsRelative,
                children: [
                  if (d.matches.isEmpty) EmptyRow(l10n.reviewNoMatches),
                  for (final m in d.matches)
                    _matchTile(
                      context,
                      m,
                      leading: Radio<String>(value: m.id),
                      onTap: () => setState(() {
                        _relativeId = m.id;
                        _relativeName = null;
                      }),
                    ),
                  ListTile(
                    key: const Key('review-search-relative'),
                    leading: const Icon(Icons.search),
                    title: Text(_relativeName ?? l10n.devoteePickDevotee),
                    onTap: _search,
                  ),
                ],
              ),
            ),
        ],
      ],
    );
    if (!canDecide) return body;
    return Column(
      children: [
        Expanded(child: body),
        _DecisionBar(
          busy: _busy,
          error: _error,
          onApprove: _approve,
          onReturn: _return,
        ),
      ],
    );
  }
}
