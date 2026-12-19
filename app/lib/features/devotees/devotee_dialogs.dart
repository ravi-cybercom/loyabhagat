import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart';
import '../../app/theme.dart';

/// Asks for a reason and returns it, or null if cancelled.
class ReasonDialog extends StatefulWidget {
  const ReasonDialog({
    required this.title,
    required this.message,
    required this.action,
    super.key,
  });

  final String title;
  final String message;
  final String action;

  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<ReasonDialog> {
  final _reason = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _reason.text.trim();
    if (v.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        spacing: AppSpace.field,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message),
          TextField(
            key: const Key('reason'),
            controller: _reason,
            autofocus: true,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: l10n.reason,
              errorText: _missing ? l10n.reasonRequired : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('reason-submit'),
          onPressed: _submit,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

/// Moves a devotee to another branch, keeping the old one in the history.
/// Pops with true when done.
class ChangeBranchDialog extends ConsumerStatefulWidget {
  const ChangeBranchDialog({required this.devotee, super.key});

  final DevoteeDetail devotee;

  @override
  ConsumerState<ChangeBranchDialog> createState() => _ChangeBranchDialogState();
}

class _ChangeBranchDialogState extends ConsumerState<ChangeBranchDialog> {
  final _reason = TextEditingController();
  String? _branchId;
  DateTime _from = DateUtils.dateOnly(DateTime.now());
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final current = widget.devotee.branch?.validFrom;
    final picked = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: current ?? DateTime(1900),
      lastDate: DateUtils.dateOnly(DateTime.now()),
    );
    if (picked != null) setState(() => _from = picked);
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (_branchId == null) {
      setState(() => _error = l10n.devoteeBranchRequired);
      return;
    }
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
          .read(devoteeRepositoryProvider)
          .changeBranch(
            widget.devotee.id,
            branchId: _branchId!,
            reason: _reason.text.trim(),
            from: _from,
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
    final branches = ref.watch(myBranchesProvider);
    final currentId = widget.devotee.branch?.branchId;

    return AlertDialog(
      title: Text(l10n.devoteeChangeBranch),
      content: SingleChildScrollView(
        child: Column(
          spacing: AppSpace.field,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            switch (branches) {
              AsyncValue(:final value?) => DropdownButtonFormField<String>(
                key: const Key('branch-change-select'),
                initialValue: _branchId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.devoteeNewBranch),
                items: [
                  for (final b in value)
                    if (b.id != currentId)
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.devoteeMoveFrom),
              subtitle: Text(DateFormat.yMMMd().format(_from)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _pickDate,
            ),
            TextField(
              key: const Key('branch-change-reason'),
              controller: _reason,
              maxLines: 2,
              decoration: InputDecoration(labelText: l10n.reason),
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
          key: const Key('branch-change-submit'),
          onPressed: _busy ? null : _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Searches devotees and returns the one picked, or null.
class DevoteePickerDialog extends ConsumerStatefulWidget {
  const DevoteePickerDialog({this.excludeId, this.title, super.key});

  final String? excludeId;

  /// Defaults to "Joined through", where the picker started.
  final String? title;

  @override
  ConsumerState<DevoteePickerDialog> createState() =>
      _DevoteePickerDialogState();
}

class _DevoteePickerDialogState extends ConsumerState<DevoteePickerDialog> {
  Timer? _debounce;
  List<DevoteeSummary> _hits = const [];
  bool _loading = false;
  int _request = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(v));
  }

  Future<void> _search(String v) async {
    final request = ++_request;
    if (v.trim().length < 2) {
      setState(() => _hits = const []);
      return;
    }
    setState(() => _loading = true);
    try {
      final page = await ref
          .read(devoteeRepositoryProvider)
          .search(query: v.trim(), includeDeceased: true, limit: 20);
      if (mounted && request == _request) {
        setState(
          () => _hits = [
            for (final h in page.items)
              if (h.id != widget.excludeId) h,
          ],
        );
      }
    } catch (_) {
      if (mounted && request == _request) setState(() => _hits = const []);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title ?? l10n.devoteeJoinedThrough),
      content: SizedBox(
        width: 400,
        height: 360,
        child: Column(
          children: [
            TextField(
              key: const Key('devotee-picker-search'),
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.devoteesSearch,
              ),
              onChanged: _onQuery,
            ),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                children: [
                  for (final h in _hits)
                    ListTile(
                      key: Key('devotee-pick-${h.id}'),
                      title: Text(h.fullName),
                      subtitle: Text(
                        [
                          h.code,
                          if (h.fatherName != null) h.fatherName!,
                          if (h.isDeceased) l10n.devoteeDeceased,
                        ].join(', '),
                      ),
                      onTap: () => Navigator.pop(context, h),
                    ),
                ],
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
      ],
    );
  }
}
