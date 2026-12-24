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
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.reviewRegistrationsTitle)),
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
                  ? Center(child: Text(l10n.reviewNone))
                  : ListView(
                      children: [
                        for (final r in rows)
                          ListTile(
                            key: Key('registration-${r.id}'),
                            title: Text(r.fullName),
                            subtitle: Text(
                              [
                                ?genderLabel(l10n, r.gender),
                                if (r.age != null) l10n.devoteeAgeYears(r.age!),
                                if (r.place != null)
                                  lang == 'gu'
                                      ? r.placeGu ?? r.place!
                                      : r.place!,
                                ?r.branchName,
                                ?r.mobile,
                              ].join(', '),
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
        maxLines: 3,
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
  return ListTile(
    key: Key('match-${m.id}'),
    leading: leading,
    onTap: onTap,
    title: Text(
      '${lang == 'gu' && m.fullNameGu != null ? m.fullNameGu! : m.fullName} (${m.devoteeCode})',
    ),
    subtitle: Text(
      [
        ?m.fatherName,
        ?genderLabel(l10n, m.gender),
        if (m.age != null) l10n.devoteeAgeYears(m.age!),
        ?m.branchName,
        ?m.mobile,
        for (final r in m.reasons) matchReasonLabel(l10n, r),
        if (m.hasSignIn) l10n.reviewHasSignIn,
      ].join(', '),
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.regFormTitle)),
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
    if (picked != null) {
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
    final p = _r.proposed;
    final address = p['address'] as Map<String, dynamic>? ?? const {};
    final ownership = HouseOwnership.fromCode(
      address['house_ownership'] as String?,
    );
    final contacts = [
      for (final c in p['contacts'] as List? ?? const [])
        (c as Map<String, dynamic>)['value'] as String,
    ];
    final dob = DateTime.tryParse(p['date_of_birth'] as String? ?? '');
    final canApprove = d.canReview && _r.status == RequestStatus.pending;
    final branches = ref.watch(registrationBranchesProvider).value ?? const [];
    final types =
        ref.watch(relationshipTypesProvider(false)).value ??
        const <RelationshipType>[];

    Widget line(String label, String? value) => value == null || value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('$label: $value'),
          );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(_r.fullName(), style: theme.textTheme.titleLarge),
            ),
            RequestStatusChip(_r.status),
          ],
        ),
        const SizedBox(height: 8),
        line(l10n.devoteeGender, genderLabel(l10n, p['gender'] as String?)),
        line(
          l10n.devoteeDob,
          dob == null ? null : dateFormatOf(context).format(dob),
        ),
        line(l10n.devoteeFather, p['father_name'] as String?),
        line(l10n.devoteeContacts, contacts.join(', ')),
        line(
          l10n.addressPlace,
          lang == 'gu' ? _r.placeGu ?? _r.place : _r.place,
        ),
        line(
          l10n.addressOwnership,
          ownership == null ? null : ownershipLabel(l10n, ownership),
        ),
        line(l10n.addressFull, address['full_address'] as String?),
        line(l10n.addressLandmark, address['landmark'] as String?),
        line(l10n.addressPostalCode, address['postal_code'] as String?),
        line(l10n.regBranch, _r.branchName),
        if (p['family_note'] != null)
          Text(l10n.reviewApplicantNote(p['family_note'] as String)),
        if (d.email != null) Text(l10n.reviewEmail(d.email!)),
        if (d.consentVersion != null)
          Text(l10n.reviewConsent(d.consentVersion!)),
        if (_r.reviewNote != null) Text(l10n.regOfficeNote(_r.reviewNote!)),
        if (d.reviewedByName != null)
          Text(l10n.reviewReviewedBy(d.reviewedByName!)),
        if (d.devoteeId != null)
          TextButton(
            key: const Key('review-open-devotee'),
            onPressed: () => context.push('/devotees/${d.devoteeId}'),
            child: Text(l10n.reviewOpenRecord),
          ),
        const Divider(height: 32),
        Text(l10n.reviewDuplicates, style: theme.textTheme.titleMedium),
        if (d.outsideMatches > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l10n.reviewOutside(d.outsideMatches),
              key: const Key('review-outside'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (d.matches.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l10n.reviewNoDuplicates),
          ),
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
                    leading: Radio<String>(value: m.id, enabled: !m.hasSignIn),
                    onTap: m.hasSignIn
                        ? null
                        : () => setState(() => _linkTo = m.id),
                  ),
              ],
            ),
          ),
        if (canApprove) ...[
          if (_linkTo == null)
            DropdownButtonFormField<String>(
              key: const Key('review-branch'),
              initialValue: branches.any((b) => b.id == _branchId)
                  ? _branchId
                  : null,
              decoration: InputDecoration(labelText: l10n.devoteeBranch),
              items: [
                for (final b in branches)
                  DropdownMenuItem(value: b.id, child: Text(b.label(lang))),
              ],
              onChanged: (v) => setState(() => _branchId = v),
            ),
          const SizedBox(height: 16),
          Text(l10n.reviewRelative, style: theme.textTheme.titleSmall),
          ListTile(
            key: const Key('review-relative'),
            contentPadding: EdgeInsets.zero,
            title: Text(_relativeName ?? l10n.reviewRelativeNone),
            trailing: _relativeId == null
                ? const Icon(Icons.search)
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      _relativeId = null;
                      _relativeName = null;
                    }),
                  ),
            onTap: _pickRelative,
          ),
          if (_relativeId != null)
            DropdownButtonFormField<String>(
              key: const Key('review-relationship'),
              initialValue: _relationshipTypeId,
              decoration: InputDecoration(labelText: l10n.reviewRelativeIs),
              items: [
                for (final t in types)
                  DropdownMenuItem(value: t.id, child: Text(t.label(lang))),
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
          if (_error != null)
            Text(
              _error!,
              key: const Key('review-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const Key('review-approve'),
                onPressed: _busy ? null : _approve,
                child: Text(l10n.reviewApprove),
              ),
              OutlinedButton(
                key: const Key('review-correct'),
                onPressed: _busy ? null : () => _return('correct'),
                child: Text(l10n.reviewCorrect),
              ),
              OutlinedButton(
                key: const Key('review-reject'),
                onPressed: _busy ? null : () => _return('reject'),
                child: Text(l10n.reviewReject),
              ),
            ],
          ),
        ],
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.reviewChangesTitle)),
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
                  ? Center(child: Text(l10n.reviewNone))
                  : ListView(
                      children: [
                        for (final r in rows)
                          ListTile(
                            key: Key('change-request-${r.id}'),
                            title: Text(
                              '${lang == 'gu' && r.fullNameGu != null ? r.fullNameGu! : r.fullName} (${r.devoteeCode})',
                            ),
                            subtitle: Text(
                              [
                                requestTypeLabel(l10n, r.type),
                                ?r.branchName,
                              ].join(', '),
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.reviewChangesTitle)),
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
    if (picked != null) {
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                requestTypeLabel(l10n, _r.type),
                style: theme.textTheme.titleLarge,
              ),
            ),
            RequestStatusChip(_r.status),
          ],
        ),
        _matchTile(context, d.devotee),
        if (note != null) Text(l10n.reviewApplicantNote(note)),
        if (_r.reviewNote != null) Text(l10n.regOfficeNote(_r.reviewNote!)),
        if (d.reviewedByName != null)
          Text(l10n.reviewReviewedBy(d.reviewedByName!)),
        const Divider(height: 32),
        if (_r.type == RequestType.profileUpdate) ...[
          Text(l10n.reviewChanges, style: theme.textTheme.titleMedium),
          for (final c in d.changes)
            Card(
              key: Key('change-field-${c.field}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      requestFieldLabel(l10n, c.field),
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${l10n.reviewOld}: ${requestValueText(l10n, c.oldValue, lang)}',
                    ),
                    Text(
                      '${l10n.reviewNew}: ${requestValueText(l10n, c.newValue, lang)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ] else ...[
          Text(
            '${_r.relationship?.label(lang) ?? ''}: ${_r.proposed['relative_name'] ?? ''}'
            '${_r.proposed['relative_mobile'] == null ? '' : ', ${_r.proposed['relative_mobile']}'}',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(l10n.reviewWhoIsRelative),
          if (d.matches.isEmpty && canDecide)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(l10n.reviewNoMatches),
            ),
          if (canDecide)
            RadioGroup<String>(
              groupValue: _relativeId,
              onChanged: (v) => setState(() {
                _relativeId = v;
                _relativeName = null;
              }),
              child: Column(
                children: [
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
                ],
              ),
            ),
          if (canDecide)
            ListTile(
              key: const Key('review-search-relative'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.search),
              title: Text(_relativeName ?? l10n.devoteePickDevotee),
              onTap: _search,
            ),
        ],
        if (canDecide) ...[
          if (_error != null)
            Text(
              _error!,
              key: const Key('review-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const Key('review-approve'),
                onPressed: _busy ? null : _approve,
                child: Text(l10n.reviewApprove),
              ),
              OutlinedButton(
                key: const Key('review-correct'),
                onPressed: _busy ? null : () => _return('correct'),
                child: Text(l10n.reviewCorrect),
              ),
              OutlinedButton(
                key: const Key('review-reject'),
                onPressed: _busy ? null : () => _return('reject'),
                child: Text(l10n.reviewReject),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
