import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/lifecycle/lifecycle_models.dart';
import '../../l10n/generated/app_localizations.dart';
import 'lifecycle_labels.dart';

/// DEV-09: date of death (approximate allowed), place and notes. Returns the
/// draft once the user has also confirmed, or null.
class MarkDeceasedDialog extends StatefulWidget {
  const MarkDeceasedDialog({
    required this.devoteeName,
    this.dateOfBirth,
    this.today,
    super.key,
  });

  final String devoteeName;
  final DateTime? dateOfBirth;

  /// For tests; defaults to now.
  final DateTime? today;

  @override
  State<MarkDeceasedDialog> createState() => _MarkDeceasedDialogState();
}

class _MarkDeceasedDialogState extends State<MarkDeceasedDialog> {
  final _place = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _date;
  bool _approximate = false;
  bool _missing = false;

  @override
  void dispose() {
    _place.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime get _today {
    final n = widget.today ?? DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? _today,
      firstDate: widget.dateOfBirth ?? DateTime(1900),
      lastDate: _today,
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        _missing = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_date == null) {
      setState(() => _missing = true);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.lifeConfirmTitle(widget.devoteeName)),
        content: Text(l10n.lifeConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('deceased-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.lifeMarkDeceased),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.pop(
      context,
      DeathDraft(
        dateOfDeath: _date!,
        isApproximate: _approximate,
        location: text(_place),
        notes: text(_notes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.lifeMarkDeceased),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.devoteeName, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            ListTile(
              key: const Key('deceased-date'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l10n.lifeDateOfDeath),
              subtitle: Text(
                _date == null
                    ? l10n.lifeChooseDate
                    : DateFormat.yMMMd().format(_date!),
                style: _missing
                    ? TextStyle(color: theme.colorScheme.error)
                    : null,
              ),
              onTap: _pickDate,
            ),
            if (_missing)
              Text(
                l10n.lifeDateRequired,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            CheckboxListTile(
              key: const Key('deceased-approximate'),
              contentPadding: EdgeInsets.zero,
              value: _approximate,
              title: Text(l10n.lifeDateApproximate),
              onChanged: (v) => setState(() => _approximate = v ?? false),
            ),
            TextField(
              key: const Key('deceased-place'),
              controller: _place,
              maxLength: 200,
              decoration: InputDecoration(labelText: l10n.lifePlace),
            ),
            TextField(
              key: const Key('deceased-notes'),
              controller: _notes,
              maxLines: 3,
              maxLength: 2000,
              decoration: InputDecoration(labelText: l10n.lifeNotes),
            ),
            const SizedBox(height: 8),
            Text(l10n.lifeDeceasedWarning, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('deceased-submit'),
          onPressed: _submit,
          child: Text(l10n.lifeMarkDeceased),
        ),
      ],
    );
  }
}

/// The choice made in the association status dialog.
typedef AssociationChoice = ({
  AssociationStatus status,
  String reason,
  String? adminNotes,
});

/// DEV-10: previous → new status, reason required, admin notes.
class AssociationStatusDialog extends StatefulWidget {
  const AssociationStatusDialog({required this.current, super.key});

  final AssociationStatus current;

  @override
  State<AssociationStatusDialog> createState() =>
      _AssociationStatusDialogState();
}

class _AssociationStatusDialogState extends State<AssociationStatusDialog> {
  final _reason = TextEditingController();
  final _notes = TextEditingController();
  AssociationStatus? _status;
  bool _tried = false;

  @override
  void dispose() {
    _reason.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();
    if (_status == null || reason.isEmpty) {
      setState(() => _tried = true);
      return;
    }
    final notes = _notes.text.trim();
    Navigator.pop<AssociationChoice>(context, (
      status: _status!,
      reason: reason,
      adminNotes: notes.isEmpty ? null : notes,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.associationChangeTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l10n.associationStatus}: '
              '${associationLabel(l10n, widget.current)}',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<AssociationStatus>(
              key: const Key('association-new-status'),
              initialValue: _status,
              decoration: InputDecoration(
                labelText: l10n.associationNewStatus,
                errorText: _tried && _status == null
                    ? l10n.associationStatusRequired
                    : null,
              ),
              items: [
                for (final s in AssociationStatus.values)
                  if (s != widget.current)
                    DropdownMenuItem(
                      key: Key('association-option-${s.code}'),
                      value: s,
                      child: Text(associationLabel(l10n, s)),
                    ),
              ],
              onChanged: (v) => setState(() => _status = v),
            ),
            TextField(
              key: const Key('association-reason'),
              controller: _reason,
              maxLines: 2,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: l10n.reason,
                errorText: _tried && _reason.text.trim().isEmpty
                    ? l10n.reasonRequired
                    : null,
              ),
            ),
            TextField(
              key: const Key('association-notes'),
              controller: _notes,
              maxLines: 3,
              maxLength: 2000,
              decoration: InputDecoration(
                labelText: l10n.associationAdminNotes,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('association-submit'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

typedef NoteDraft = ({NoteType type, String note, NoteVisibility visibility});

/// DEV-11: write a note and choose who can see it.
class AddNoteDialog extends StatefulWidget {
  const AddNoteDialog({required this.canWriteAdminOnly, super.key});

  final bool canWriteAdminOnly;

  @override
  State<AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends State<AddNoteDialog> {
  final _note = TextEditingController();
  NoteType _type = NoteType.general;
  late NoteVisibility _visibility = widget.canWriteAdminOnly
      ? NoteVisibility.adminOnly
      : NoteVisibility.adminAndEditor;
  bool _missing = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _note.text.trim();
    if (v.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.pop<NoteDraft>(context, (
      type: _type,
      note: v,
      visibility: _visibility,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.adminNoteAdd),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<NoteType>(
              key: const Key('note-type'),
              initialValue: _type,
              decoration: InputDecoration(labelText: l10n.adminNoteType),
              items: [
                for (final t in NoteType.values)
                  DropdownMenuItem(
                    value: t,
                    child: Text(noteTypeLabel(l10n, t)),
                  ),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            TextField(
              key: const Key('note-text'),
              controller: _note,
              autofocus: true,
              maxLines: 4,
              maxLength: 4000,
              decoration: InputDecoration(
                labelText: l10n.adminNoteText,
                errorText: _missing ? l10n.adminNoteRequired : null,
              ),
            ),
            if (widget.canWriteAdminOnly) ...[
              Text(l10n.noteVisibility),
              const SizedBox(height: 8),
              SegmentedButton<NoteVisibility>(
                key: const Key('note-visibility'),
                segments: [
                  for (final v in NoteVisibility.values)
                    ButtonSegment(
                      value: v,
                      label: Text(visibilityLabel(l10n, v)),
                    ),
                ],
                selected: {_visibility},
                onSelectionChanged: (s) =>
                    setState(() => _visibility = s.first),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('note-submit'),
          onPressed: _submit,
          child: Text(l10n.adminNoteAdd),
        ),
      ],
    );
  }
}
