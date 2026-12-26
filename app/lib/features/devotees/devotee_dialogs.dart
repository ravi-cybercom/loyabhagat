import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';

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
      content: SingleChildScrollView(
        child: Column(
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
            DateField(
              label: l10n.devoteeMoveFrom,
              value: _from,
              emptyText: l10n.notSet,
              firstDate: widget.devotee.branch?.validFrom,
              canClear: false,
              onChanged: (d) => setState(() => _from = d ?? _from),
            ),
            TextField(
              key: const Key('branch-change-reason'),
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
  String _query = '';
  String? _error;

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
    final query = v.trim();
    if (query.length < 2) {
      setState(() {
        _query = query;
        _hits = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _query = query;
      _loading = true;
    });
    List<DevoteeSummary> hits = const [];
    String? error;
    try {
      final page = await ref
          .read(devoteeRepositoryProvider)
          .search(query: query, includeDeceased: true, limit: 20);
      hits = [
        for (final h in page.items)
          if (h.id != widget.excludeId) h,
      ];
    } catch (e) {
      error = '$e';
    }
    if (!mounted || request != _request) return;
    setState(() {
      _hits = hits;
      _error = error;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    return AlertDialog(
      title: Text(widget.title ?? l10n.devoteeJoinedThrough),
      content: PickerBody(
        field: TextField(
          key: const Key('devotee-picker-search'),
          autofocus: true,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: l10n.devoteesSearch,
          ),
          onChanged: _onQuery,
        ),
        loading: _loading,
        message:
            _error ??
            (_query.length < 2
                ? l10n.pickerHint
                : _hits.isEmpty && !_loading
                ? l10n.devoteePickNoMatch
                : null),
        children: [
          for (final h in _hits)
            ListTile(
              key: Key('devotee-pick-${h.id}'),
              contentPadding: EdgeInsets.zero,
              leading: PersonAvatar(name: h.fullName, deceased: h.isDeceased),
              title: Text(localName(h.fullName, h.fullNameGu, lang)),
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
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
