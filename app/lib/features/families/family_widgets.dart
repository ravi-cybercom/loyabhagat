import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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

/// A section heading with an optional button on the right.
class FamilyHeader extends StatelessWidget {
  const FamilyHeader(this.title, {this.action, super.key});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, action == null ? 20 : 8, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary),
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// One person in a family list. Opens their profile when they are in the
/// user's areas; someone outside shows name, branch and life status only.
class FamilyPersonTile extends StatelessWidget {
  const FamilyPersonTile({
    required this.person,
    this.relation,
    this.lines = const [],
    this.trailing,
    super.key,
  });

  final FamilyPerson person;

  /// How they are related, shown first under the name.
  final String? relation;
  final List<String> lines;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final p = person;
    final branch = p.branch(lang);
    final subtitle = [
      ?relation,
      if (p.isDeceased) l10n.devoteeDeceased,
      ?branch,
      if (!p.inScope) l10n.familyOutsideArea,
      ...lines,
    ];
    return ListTile(
      leading: CircleAvatar(
        child: p.isDeceased
            ? const Icon(Icons.local_florist_outlined, size: 20)
            : Text(p.fullName.isEmpty ? '?' : p.fullName[0]),
      ),
      title: Text(p.name(lang)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle.join(' · ')),
      isThreeLine: subtitle.length > 2,
      trailing: trailing,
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

/// A date row that opens a date picker; [value] null reads [emptyText].
class DateField extends StatelessWidget {
  const DateField({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.emptyText,
    this.firstDate,
    this.fieldKey,
    super.key,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String emptyText;
  final DateTime? firstDate;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) => ListTile(
    key: fieldKey,
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(
      value == null ? emptyText : DateFormat.yMMMd().format(value!),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (value != null)
          IconButton(
            icon: const Icon(Icons.clear),
            tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
            onPressed: () => onChanged(null),
          ),
        const Icon(Icons.calendar_today_outlined),
      ],
    ),
    onTap: () async {
      final today = DateUtils.dateOnly(DateTime.now());
      final picked = await showDatePicker(
        context: context,
        initialDate: value ?? today,
        firstDate: firstDate ?? DateTime(1900),
        lastDate: today,
      );
      if (picked != null) onChanged(picked);
    },
  );
}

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
            const SizedBox(height: 8),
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
              const SizedBox(height: 8),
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
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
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
