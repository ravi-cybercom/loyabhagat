import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/family/family_models.dart';
import '../../core/family/family_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../devotees/devotee_dialogs.dart';
import '../geography/geo_widgets.dart' show languageOf;
import '../../app/theme.dart';
import '../../shared/ui.dart';

String membershipTypeLabel(AppLocalizations l10n, String type) =>
    switch (type) {
      'birth' => l10n.membershipBirth,
      'marriage' => l10n.membershipMarriage,
      'adoption' => l10n.membershipAdoption,
      _ => l10n.membershipOther,
    };

/// Runs [action], shows [done] or the error, then calls [refresh].
Future<bool> runFamilyAction(
  BuildContext context,
  Future<void> Function() action,
  VoidCallback refresh,
  String done,
) async {
  try {
    await action();
    refresh();
    if (context.mounted) showMessage(context, done);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, '$e');
    return false;
  }
}

/// One person in a family list. Opens their profile when they are in the
/// user's areas; someone outside shows name, branch and life status only.
class FamilyPersonTile extends StatelessWidget {
  const FamilyPersonTile({
    required this.person,
    this.relation,
    this.lines = const [],
    this.pills = const [],
    this.trailing,
    super.key,
  });

  final FamilyPerson person;

  /// How they are related, shown first under the name.
  final String? relation;
  final List<String> lines;

  /// Short facts shown as pills, before the person's own status.
  final List<Widget> pills;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final p = person;
    final branch = p.branch(lang);
    final first = [?relation, ?branch].join(', ');
    final hasSubtitle =
        first.isNotEmpty ||
        lines.isNotEmpty ||
        pills.isNotEmpty ||
        p.isDeceased ||
        !p.inScope;
    return ListTile(
      leading: PersonAvatar(name: p.name(lang), deceased: p.isDeceased),
      title: Text(p.name(lang)),
      subtitle: !hasSubtitle
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (first.isNotEmpty) Text(first),
                for (final line in lines) Text(line),
                PillRow([
                  ...pills,
                  if (p.isDeceased) StatusPill(l10n.devoteeDeceased),
                  if (!p.inScope) StatusPill(l10n.familyOutsideArea),
                ]),
              ],
            ),
      trailing:
          trailing ?? (p.inScope ? const Icon(Icons.chevron_right) : null),
      onTap: p.inScope ? () => context.push('/devotees/${p.id}') : null,
    );
  }
}

/// Picks a devotee, or null. Uses the devotee search.
Future<DevoteeSummary?> pickDevotee(
  BuildContext context, {
  required String title,
  String? excludeId,
}) => showDialog<DevoteeSummary>(
  context: context,
  builder: (_) => DevoteePickerDialog(title: title, excludeId: excludeId),
);

/// Adds a family or changes one. Pops with the family's id when saved.
class FamilyFormDialog extends ConsumerStatefulWidget {
  const FamilyFormDialog({this.family, super.key});

  /// Null to add a new family.
  final FamilyDetail? family;

  @override
  ConsumerState<FamilyFormDialog> createState() => _FamilyFormDialogState();
}

class _FamilyFormDialogState extends ConsumerState<FamilyFormDialog> {
  late final _name = TextEditingController(text: widget.family?.name);
  late final _nameGu = TextEditingController(text: widget.family?.nameGu);
  late final _notes = TextEditingController(text: widget.family?.notes);
  late String? _branchId = widget.family?.branchId;
  late String? _headId = widget.family?.headDevoteeId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _nameGu, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final name = _text(_name);
    if (name == null) {
      setState(() => _error = l10n.familyNameRequired);
      return;
    }
    if (_branchId == null) {
      setState(() => _error = l10n.familyBranchRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(familyRepositoryProvider);
    try {
      final f = widget.family;
      final String id;
      if (f == null) {
        id = await repo.createFamily(
          name: name,
          nameGu: _text(_nameGu),
          branchId: _branchId!,
          notes: _text(_notes),
        );
      } else {
        await repo.updateFamily(
          f.id,
          name: name,
          nameGu: _text(_nameGu),
          branchId: _branchId!,
          headDevoteeId: _headId,
          notes: _text(_notes),
        );
        id = f.id;
      }
      if (mounted) Navigator.pop(context, id);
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
    final f = widget.family;
    final branches = ref.watch(myBranchesProvider);

    // The family's own branch stays offered even if it is outside the
    // user's areas, so saving other changes keeps it.
    List<BranchOption> options(List<BranchOption> mine) => [
      ...mine,
      if (f?.branchId != null && !mine.any((b) => b.id == f!.branchId))
        BranchOption(f!.branchId!, '', f.branchName ?? '', f.branchNameGu),
    ];

    return AlertDialog(
      title: Text(f == null ? l10n.familyNew : l10n.familyEdit),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('family-name'),
              controller: _name,
              autofocus: f == null,
              decoration: InputDecoration(labelText: l10n.familyName),
            ),
            TextField(
              key: const Key('family-name-gu'),
              controller: _nameGu,
              decoration: InputDecoration(labelText: l10n.familyNameGu),
            ),
            switch (branches) {
              AsyncValue(:final value?) => DropdownButtonFormField<String>(
                key: const Key('family-branch'),
                initialValue: _branchId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.familyBranch),
                items: [
                  for (final b in options(value))
                    DropdownMenuItem(
                      value: b.id,
                      child: Text(localName(b.name, b.nameGu, lang)),
                    ),
                ],
                onChanged: (v) => setState(() => _branchId = v),
              ),
              AsyncValue(:final error?) => Text('$error'),
              _ => const LinearProgressIndicator(),
            },
            if (f != null && f.members.isNotEmpty) ...[
              DropdownButtonFormField<String?>(
                key: const Key('family-head'),
                initialValue: _headId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.familyHead),
                items: [
                  DropdownMenuItem(child: Text(l10n.familyNoHead)),
                  for (final m in f.members)
                    DropdownMenuItem(
                      value: m.person.id,
                      child: Text(m.person.name(lang)),
                    ),
                ],
                onChanged: (v) => setState(() => _headId = v),
              ),
            ],
            TextField(
              key: const Key('family-notes'),
              controller: _notes,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(labelText: l10n.familyNotes),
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
          key: const Key('family-save'),
          onPressed: _busy ? null : _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Asks how a devotee belongs to a family. Pops with the choice.
class MembershipChoiceDialog extends StatefulWidget {
  const MembershipChoiceDialog({required this.name, super.key});

  final String name;

  @override
  State<MembershipChoiceDialog> createState() => _MembershipChoiceDialogState();
}

typedef MembershipChoice = ({String type, bool makePrimary});

class _MembershipChoiceDialogState extends State<MembershipChoiceDialog> {
  String _type = 'birth';
  bool _primary = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.name),
      content: Column(
        spacing: AppSpace.field,
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('membership-type'),
            initialValue: _type,
            decoration: InputDecoration(labelText: l10n.familyMembershipType),
            items: [
              for (final t in ['birth', 'marriage', 'adoption', 'other'])
                DropdownMenuItem(
                  value: t,
                  child: Text(membershipTypeLabel(l10n, t)),
                ),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'birth'),
          ),
          CheckboxListTile(
            key: const Key('membership-primary'),
            contentPadding: EdgeInsets.zero,
            value: _primary,
            title: Text(l10n.familyMakePrimary),
            onChanged: (v) => setState(() => _primary = v ?? false),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('membership-save'),
          onPressed: () => Navigator.pop<MembershipChoice>(context, (
            type: _type,
            makePrimary: _primary,
          )),
          child: Text(l10n.add),
        ),
      ],
    );
  }
}
