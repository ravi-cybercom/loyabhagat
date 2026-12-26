import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_models.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart' show languageOf;
import 'family_widgets.dart';
import '../../shared/ui.dart';
import '../../app/theme.dart';

/// The relatives part of a devotee's profile: entered, worked out, and what
/// has ended. Hidden for users without
/// family access.
class DevoteeFamilySection extends ConsumerWidget {
  const DevoteeFamilySection({
    required this.devoteeId,
    required this.devoteeName,
    required this.isAlive,
    super.key,
  });

  final String devoteeId;
  final String devoteeName;
  final bool isAlive;

  void _refresh(WidgetRef ref) => ref
    ..invalidate(devoteeFamilyProvider)
    ..invalidate(familyTreeProvider);

  Future<void> _action(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context);
    switch (action) {
      case 'relative':
        final done = await showDialog<bool>(
          context: context,
          builder: (_) => AddRelativeDialog(devoteeId: devoteeId),
        );
        if (done == true && context.mounted) {
          _refresh(ref);
          showMessage(context, l10n.relativeAdded);
        }
      case 'marriage':
        final done = await context.push<bool>('/devotees/$devoteeId/marriage');
        if (done == true) _refresh(ref);
    }
  }

  Future<void> _end(
    BuildContext context,
    WidgetRef ref,
    RelationshipLink link,
  ) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => EndRelationshipDialog(link: link),
    );
    if (done == true && context.mounted) {
      _refresh(ref);
      showMessage(context, AppLocalizations.of(context).relationEndDone);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final loaded = ref.watch(devoteeFamilyProvider(devoteeId));
    final info = loaded.value;
    if (info == null && loaded.hasError) {
      return SectionCard(
        title: l10n.devoteeRelatives,
        children: [
          ErrorRow(
            '${loaded.error}',
            onRetry: () => ref.invalidate(devoteeFamilyProvider(devoteeId)),
          ),
        ],
      );
    }
    if (info == null || (info.isEmpty && !info.canManage)) {
      return const SizedBox.shrink();
    }
    final date = dateFormatOf(context);

    String range(DateTime? from, DateTime? to) => [
      if (from != null && to != null)
        l10n.devoteeFromTo(date.format(from), date.format(to))
      else if (from != null)
        l10n.devoteeSince(date.format(from))
      else if (to != null)
        date.format(to),
    ].join();

    return Column(
      key: const Key('devotee-family-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: l10n.devoteeRelatives,
          action: info.canManage
              ? PopupMenuButton<String>(
                  key: const Key('devotee-family-actions'),
                  icon: Icon(
                    Icons.add,
                    color: AppColors.of(context).accentText,
                  ),
                  tooltip: l10n.add,
                  onSelected: (v) => _action(context, ref, v),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      key: const Key('devotee-add-relative'),
                      value: 'relative',
                      child: Text(l10n.devoteeAddRelative),
                    ),
                    if (isAlive && info.spouse == null)
                      PopupMenuItem(
                        key: const Key('devotee-record-marriage'),
                        value: 'marriage',
                        child: Text(l10n.devoteeRecordMarriage),
                      ),
                  ],
                )
              : null,
          children: [
            if (info.relationships.isEmpty && info.derived.isEmpty)
              EmptyRow(l10n.devoteeNoRelatives),
            for (final r in info.relationships)
              FamilyPersonTile(
                key: Key('devotee-relative-${r.person.id}'),
                person: r.person,
                relation: r.label(lang),
                lines: [
                  if (r.validFrom != null)
                    l10n.devoteeSince(date.format(r.validFrom!)),
                ],
                trailing: info.canManage
                    ? IconButton(
                        key: Key('devotee-relative-end-${r.person.id}'),
                        tooltip: l10n.relationEnd,
                        icon: const Icon(Icons.link_off),
                        onPressed: () => _end(context, ref, r),
                      )
                    : null,
              ),
            for (final r in info.derived)
              FamilyPersonTile(
                key: Key('devotee-derived-${r.person.id}'),
                person: r.person,
                relation: r.via(lang) == null
                    ? r.label(lang)
                    : l10n.familyThrough(r.label(lang), r.via(lang)!),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('devotee-family-tree'),
                  icon: const Icon(Icons.account_tree_outlined, size: 20),
                  label: Text(l10n.navFamilyTree),
                  onPressed: () => context.go('/family-tree?of=$devoteeId'),
                ),
              ),
            ),
          ],
        ),
        if (info.history.isNotEmpty)
          SectionCard(
            children: [
              ExpansionTile(
                key: const Key('devotee-family-history'),
                title: Text(l10n.devoteeFamilyHistory(info.history.length)),
                children: [
                  for (final r in info.history)
                    FamilyPersonTile(
                      person: r.person,
                      relation: r.label(lang),
                      lines: [
                        range(r.validFrom, r.validTo),
                        if (r.endReason != null)
                          r.endKind == 'mistake'
                              ? l10n.relationMistake(r.endReason!)
                              : l10n.relationEnded(r.endReason!),
                      ].where((s) => s.isNotEmpty).toList(),
                    ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}

/// Adds "`relative` is this devotee's `relationship`"; the reverse is added
/// by the server. Pops with true when saved.
class AddRelativeDialog extends ConsumerStatefulWidget {
  const AddRelativeDialog({required this.devoteeId, this.typeCode, super.key});

  final String devoteeId;

  /// The relationship to start with, such as 'father'.
  final String? typeCode;

  @override
  ConsumerState<AddRelativeDialog> createState() => _AddRelativeDialogState();
}

class _AddRelativeDialogState extends ConsumerState<AddRelativeDialog> {
  DevoteeSummary? _relative;
  String? _typeId;
  DateTime? _since;
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    final l10n = AppLocalizations.of(context);
    final picked = await pickDevotee(
      context,
      title: l10n.relativePick,
      excludeId: widget.devoteeId,
    );
    if (picked != null && mounted) {
      setState(() {
        _relative = picked;
        _typeId = ref
            .read(relationshipTypesProvider(false))
            .value
            ?.where(
              (t) => t.code == widget.typeCode && t.fitsGender(picked.gender),
            )
            .firstOrNull
            ?.id;
      });
    }
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (_relative == null) {
      setState(() => _error = l10n.relativePersonRequired);
      return;
    }
    if (_typeId == null) {
      setState(() => _error = l10n.relativeTypeRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(familyRepositoryProvider)
          .addRelationship(
            fromId: _relative!.id,
            typeId: _typeId!,
            toId: widget.devoteeId,
            validFrom: _since,
          );
      if (mounted) Navigator.pop(context, true);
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
    final types = ref.watch(relationshipTypesProvider(false));
    final r = _relative;

    return AlertDialog(
      title: Text(l10n.relativeAddTitle),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PickerField(
              key: const Key('relative-pick'),
              label: l10n.relativePick,
              value: r?.fullName,
              helperText: r?.code,
              icon: Icons.person_search_outlined,
              onTap: _busy ? null : _pick,
            ),
            if (r != null)
              switch (types) {
                AsyncValue(:final value?) => DropdownButtonFormField<String>(
                  key: const Key('relative-type'),
                  initialValue: _typeId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.relativeIsThe(r.fullName),
                  ),
                  items: [
                    for (final t in value)
                      if (t.fitsGender(r.gender))
                        DropdownMenuItem(
                          value: t.id,
                          child: Text(t.label(lang)),
                        ),
                  ],
                  onChanged: (v) => setState(() => _typeId = v),
                ),
                AsyncValue(:final error?) => Text('$error'),
                _ => const LinearProgressIndicator(),
              },
            DateField(
              fieldKey: const Key('relative-since'),
              label: l10n.relativeSince,
              value: _since,
              emptyText: l10n.relativeNoDate,
              onChanged: (v) => setState(() => _since = v),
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
          key: const Key('relative-save'),
          onPressed: _busy ? null : _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Ends a relationship (and its reverse): it ended, or it was a mistake.
/// Pops with true when done.
class EndRelationshipDialog extends ConsumerStatefulWidget {
  const EndRelationshipDialog({required this.link, super.key});

  final RelationshipLink link;

  @override
  ConsumerState<EndRelationshipDialog> createState() =>
      _EndRelationshipDialogState();
}

class _EndRelationshipDialogState extends ConsumerState<EndRelationshipDialog> {
  final _reason = TextEditingController();
  String _kind = 'ended';
  DateTime? _on = DateUtils.dateOnly(DateTime.now());
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = l10n.reasonRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(familyRepositoryProvider)
          .endRelationship(
            widget.link.relationshipId,
            kind: _kind,
            reason: _reason.text.trim(),
            on: _on,
          );
      if (mounted) Navigator.pop(context, true);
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
    return AlertDialog(
      title: Text(l10n.relationEndTitle(widget.link.person.name(lang))),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.relationEndMessage),
            RadioGroup<String>(
              groupValue: _kind,
              onChanged: (v) => setState(() => _kind = v ?? 'ended'),
              child: Column(
                children: [
                  RadioListTile<String>(
                    key: const Key('relation-end-ended'),
                    contentPadding: EdgeInsets.zero,
                    value: 'ended',
                    title: Text(l10n.relationEndKindEnded),
                  ),
                  RadioListTile<String>(
                    key: const Key('relation-end-mistake'),
                    contentPadding: EdgeInsets.zero,
                    value: 'mistake',
                    title: Text(l10n.relationEndKindMistake),
                  ),
                ],
              ),
            ),
            if (_kind == 'ended')
              DateField(
                label: l10n.relationEndOn,
                value: _on,
                emptyText: l10n.relativeNoDate,
                firstDate: widget.link.validFrom,
                onChanged: (v) => setState(() => _on = v),
              ),
            TextField(
              key: const Key('relation-end-reason'),
              controller: _reason,
              maxLines: 2,
              decoration: InputDecoration(labelText: l10n.reason),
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
          key: const Key('relation-end-submit'),
          onPressed: _busy ? null : _save,
          child: Text(l10n.relationEnd),
        ),
      ],
    );
  }
}
