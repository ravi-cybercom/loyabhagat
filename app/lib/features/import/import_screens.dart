import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/devotee/devotee_providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/geo/geo_models.dart';
import '../../core/import/import_fields.dart';
import '../../core/import/import_models.dart';
import '../../core/import/import_providers.dart';
import '../../core/import/spreadsheet_reader.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';

/// How a picked file is read. Runs in a background isolate so a large file
/// does not freeze the screen; tests swap in a direct call.
final spreadsheetReaderProvider =
    Provider<Future<SpreadsheetData> Function(SpreadsheetSource)>(
      (ref) =>
          (source) => compute(readSpreadsheet, source),
    );

const _stageBatch = 1000;
const _validateBatch = 1000;
const _commitBatch = 200;

String importFieldLabel(AppLocalizations l10n, String code) => switch (code) {
  'first_name' => l10n.impFieldFirstName,
  'middle_name' => l10n.impFieldMiddleName,
  'surname' => l10n.impFieldSurname,
  'father_name' => l10n.impFieldFatherName,
  'first_name_gu' => l10n.impFieldFirstNameGu,
  'middle_name_gu' => l10n.impFieldMiddleNameGu,
  'surname_gu' => l10n.impFieldSurnameGu,
  'gender' => l10n.impFieldGender,
  'date_of_birth' => l10n.impFieldDob,
  'blood_group' => l10n.impFieldBloodGroup,
  'education' => l10n.impFieldEducation,
  'occupation' => l10n.impFieldOccupation,
  'joined_sansthan_on' => l10n.impFieldJoined,
  'notes' => l10n.impFieldNotes,
  'mobile' => l10n.impFieldMobile,
  'mobile_is_whatsapp' => l10n.impFieldWhatsapp,
  'other_mobile' => l10n.impFieldOtherMobile,
  'landline' => l10n.impFieldLandline,
  'email' => l10n.impFieldEmail,
  'branch' => l10n.impFieldBranch,
  'home_address' || 'native_address' => l10n.impFieldAddress,
  'home_landmark' => l10n.impFieldLandmark,
  'home_postal_code' || 'native_postal_code' => l10n.impFieldPostalCode,
  'home_ownership' || 'native_ownership' => l10n.impFieldOwnership,
  'home_country' || 'native_country' => l10n.impFieldCountry,
  'home_state' || 'native_state' => l10n.impFieldState,
  'home_district' || 'native_district' => l10n.impFieldDistrict,
  'home_city' || 'native_city' => l10n.impFieldCity,
  'home_area' || 'native_area' => l10n.impFieldArea,
  _ => code,
};

String _groupLabel(AppLocalizations l10n, ImportFieldGroup g) => switch (g) {
  ImportFieldGroup.names => l10n.impGroupNames,
  ImportFieldGroup.personal => l10n.impGroupPersonal,
  ImportFieldGroup.contact => l10n.impGroupContact,
  ImportFieldGroup.branch => l10n.impGroupBranch,
  ImportFieldGroup.home => l10n.impGroupHome,
  ImportFieldGroup.native => l10n.impGroupNative,
};

String importStatusLabel(AppLocalizations l10n, ImportStatus s) => switch (s) {
  ImportStatus.mapping => l10n.impStatusMapping,
  ImportStatus.validating => l10n.impStatusValidating,
  ImportStatus.ready => l10n.impStatusReady,
  ImportStatus.importing => l10n.impStatusImporting,
  ImportStatus.done => l10n.impStatusDone,
  ImportStatus.failed => l10n.impStatusFailed,
  ImportStatus.cancelled => l10n.impStatusCancelled,
};

String _readError(AppLocalizations l10n, Object e) => switch (e) {
  SpreadsheetException(code: 'unsupported') => l10n.impFileUnsupported,
  SpreadsheetException(code: 'empty') => l10n.impFileEmpty,
  SpreadsheetException(code: 'too_many_rows') => l10n.impFileTooBig(
    maxImportRows,
  ),
  SpreadsheetException() => l10n.impFileUnreadable,
  _ => '$e',
};

// =============================================================================
// IMP-01: import history
// =============================================================================

class ImportHistoryScreen extends ConsumerWidget {
  const ImportHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final jobs = ref.watch(importJobsProvider);
    return Scaffold(
      key: const Key('import-history'),
      appBar: AppBar(title: Text(l10n.impTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('import-new'),
        onPressed: () => context.go('/menu/import/new'),
        icon: const Icon(Icons.upload_file),
        label: Text(l10n.impNew),
      ),
      body: AsyncView(
        value: jobs,
        onRetry: () => ref.invalidate(importJobsProvider),
        builder: (list) => list.isEmpty
            ? EmptyState(icon: Icons.upload_file, text: l10n.impNone)
            : RefreshIndicator(
                onRefresh: () => ref.refresh(importJobsProvider.future),
                child: ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 96),
                  children: [
                    for (final j in list)
                      ListTile(
                        key: Key('import-job-${j.id}'),
                        leading: IconDisc(
                          j.status == ImportStatus.done
                              ? Icons.task_alt
                              : j.status.isOpen
                              ? Icons.pending_outlined
                              : Icons.block,
                        ),
                        title: Text(j.fileName),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                if (j.status == ImportStatus.done)
                                  l10n.impSavedOf(
                                    j.counts.imported,
                                    j.totalRows,
                                  )
                                else
                                  l10n.impRows(j.totalRows),
                                if (j.createdAt != null)
                                  dateFormatOf(context)
                                      .add_jm()
                                      .format(j.createdAt!),
                                if (!j.mine && j.startedByName != null)
                                  l10n.impBy(j.startedByName!),
                              ].join(', '),
                            ),
                            PillRow([
                              StatusPill(
                                importStatusLabel(l10n, j.status),
                                tone: switch (j.status) {
                                  ImportStatus.done => PillTone.success,
                                  ImportStatus.failed => PillTone.error,
                                  ImportStatus.cancelled => PillTone.neutral,
                                  _ => PillTone.accent,
                                },
                              ),
                            ]),
                          ],
                        ),
                        onTap: j.mine
                            ? () => context.go('/menu/import/${j.id}')
                            : null,
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

// =============================================================================
// IMP-02 and IMP-03: choose the file, then the columns
// =============================================================================

class ImportNewScreen extends ConsumerStatefulWidget {
  const ImportNewScreen({super.key});

  @override
  ConsumerState<ImportNewScreen> createState() => _ImportNewScreenState();
}

class _ImportNewScreenState extends ConsumerState<ImportNewScreen> {
  String? _fileName;
  Uint8List? _bytes;
  SpreadsheetData? _data;
  String? _error;
  bool _reading = false;
  bool _starting = false;

  Future<void> _pick() async {
    final l10n = AppLocalizations.of(context);
    final picked = await ref.read(importFileServiceProvider).pick();
    if (picked == null || !mounted) return;
    setState(() {
      _reading = true;
      _error = null;
      _data = null;
    });
    try {
      final bytes = Uint8List.fromList(picked.bytes);
      final data = await ref.read(spreadsheetReaderProvider)(
        SpreadsheetSource(picked.name, bytes),
      );
      if (!mounted) return;
      setState(() {
        _fileName = picked.name;
        _bytes = bytes;
        _data = data;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _readError(l10n, e));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _start(Map<String, String> mapping, String? branchId) async {
    final data = _data!;
    final repo = ref.read(importRepositoryProvider);
    setState(() => _starting = true);
    try {
      final path = await repo.uploadFile(_fileName!, _bytes!);
      final id = await repo.createJob(
        fileName: _fileName!,
        fileType: data.fileType,
        filePath: path,
        headers: data.headers,
        totalRows: data.rows.length,
      );
      await repo.setMapping(id, mapping, defaultBranchId: branchId);
      ref.read(importFileCacheProvider)[id] = data;
      ref.invalidate(importJobsProvider);
      if (mounted) context.go('/menu/import/$id');
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final data = _data;
    return Scaffold(
      key: const Key('import-new-screen'),
      appBar: AppBar(title: Text(l10n.impNew)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.impChooseHelp),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('import-pick'),
            onPressed: _reading || _starting ? null : _pick,
            icon: const Icon(Icons.attach_file),
            label: Text(
              data == null ? l10n.impChooseFile : l10n.impChooseOther,
            ),
          ),
          if (_reading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            Text(l10n.impReading),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(_error!, key: const Key('import-file-error')),
          ],
          if (data != null) ...[
            const SizedBox(height: 12),
            ListTile(
              key: const Key('import-file-info'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.table_chart_outlined),
              title: Text(_fileName!),
              subtitle: Text(
                l10n.impFileInfo(data.rows.length, data.headers.length),
              ),
            ),
            const Divider(),
            MappingEditor(
              headers: data.headers,
              initial: guessMapping(data.headers),
              busy: _starting,
              submitLabel: l10n.impCheckRows(data.rows.length),
              onSubmit: _start,
            ),
          ],
        ],
      ),
    );
  }
}

/// Choose which heading feeds each field (IMP-03), with saved mappings and a
/// branch for rows that name none.
class MappingEditor extends ConsumerStatefulWidget {
  const MappingEditor({
    required this.headers,
    required this.initial,
    required this.onSubmit,
    required this.submitLabel,
    this.initialBranchId,
    this.busy = false,
    super.key,
  });

  final List<String> headers;
  final Map<String, String> initial;
  final String? initialBranchId;
  final bool busy;
  final String submitLabel;
  final Future<void> Function(
    Map<String, String> mapping,
    String? defaultBranchId,
  )
  onSubmit;

  @override
  ConsumerState<MappingEditor> createState() => _MappingEditorState();
}

class _MappingEditorState extends ConsumerState<MappingEditor> {
  late Map<String, String> _mapping = fitMapping(
    widget.initial,
    widget.headers,
  );
  late String? _branchId = widget.initialBranchId;

  Future<void> _saveTemplate() async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.impSaveMapping),
        content: TextField(
          key: const Key('import-template-name'),
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: l10n.impMappingName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('import-template-save'),
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await ref.read(importRepositoryProvider).saveTemplate(name, _mapping);
      ref.invalidate(importTemplatesProvider);
      if (mounted) showMessage(context, l10n.impMappingSaved(name));
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final templates = ref.watch(importTemplatesProvider).value ?? const [];
    final branches = ref.watch(myBranchesProvider).value ?? const [];
    final missing = missingRequired(
      _mapping,
      hasDefaultBranch: _branchId != null,
    );
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.impMapTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(l10n.impMapHelp),
        if (templates.isNotEmpty) ...[
          const SizedBox(height: AppSpace.field),
          DropdownButtonFormField<String>(
            key: const Key('import-template'),
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.impUseMapping),
            items: [
              for (final t in templates)
                DropdownMenuItem(value: t.id, child: Text(t.name)),
            ],
            onChanged: (id) {
              final t = templates.firstWhere((t) => t.id == id);
              setState(() => _mapping = fitMapping(t.mapping, widget.headers));
            },
          ),
        ],
        for (final group in ImportFieldGroup.values) ...[
          const SizedBox(height: AppSpace.section),
          Text(_groupLabel(l10n, group), style: AppTheme.sectionStyle(context)),
          if (group == ImportFieldGroup.home ||
              group == ImportFieldGroup.native)
            Text(l10n.impPlaceHelp, style: theme.textTheme.bodySmall),
          for (final f in importFields.where((f) => f.group == group))
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.field),
              child: DropdownButtonFormField<String?>(
                key: Key('map-${f.code}'),
                initialValue: _mapping[f.code],
                isExpanded: true,
                decoration: InputDecoration(
                  labelText:
                      '${importFieldLabel(l10n, f.code)}${f.required ? ' *' : ''}',
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.impNotInFile),
                  ),
                  for (final h in widget.headers)
                    DropdownMenuItem<String?>(value: h, child: Text(h)),
                ],
                onChanged: (h) => setState(() {
                  if (h == null) {
                    _mapping.remove(f.code);
                  } else {
                    _mapping = {..._mapping, f.code: h};
                  }
                }),
              ),
            ),
          if (group == ImportFieldGroup.branch)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.field),
              child: DropdownButtonFormField<String?>(
                key: const Key('import-default-branch'),
                initialValue: _branchId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.impDefaultBranch),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.impNoDefaultBranch),
                  ),
                  for (final b in branches)
                    DropdownMenuItem<String?>(
                      value: b.id,
                      child: Text(
                        '${b.code}, ${localName(b.name, b.nameGu, lang)}',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _branchId = v),
              ),
            ),
        ],
        const SizedBox(height: 16),
        if (missing.isNotEmpty)
          Text(
            l10n.impMissing(
              missing.map((c) => importFieldLabel(l10n, c)).join(', '),
            ),
            key: const Key('import-missing'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            TextButton.icon(
              key: const Key('import-save-template'),
              onPressed: _mapping.isEmpty ? null : _saveTemplate,
              icon: const Icon(Icons.bookmark_add_outlined),
              label: Text(l10n.impSaveMapping),
            ),
            FilledButton(
              key: const Key('import-start'),
              onPressed: missing.isEmpty && !widget.busy
                  ? () => widget.onSubmit(Map.of(_mapping), _branchId)
                  : null,
              child: widget.busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(widget.submitLabel),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// =============================================================================
// IMP-04 to IMP-06: one import, from checks to summary
// =============================================================================

class ImportJobScreen extends ConsumerWidget {
  const ImportJobScreen({required this.jobId, super.key});

  final String jobId;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.impCancelTitle),
        content: Text(l10n.impCancelBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.impKeepGoing),
          ),
          FilledButton(
            key: const Key('import-cancel-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.impCancel),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(importRepositoryProvider).cancel(jobId);
      ref.invalidate(importJobProvider(jobId));
      ref.invalidate(importJobsProvider);
    } catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final job = ref.watch(importJobProvider(jobId));
    final open = job.value?.status.isOpen ?? false;
    return Scaffold(
      key: const Key('import-job-screen'),
      appBar: AppBar(
        title: Text(job.value?.fileName ?? l10n.impTitle),
        actions: [
          if (open)
            IconButton(
              key: const Key('import-cancel'),
              tooltip: l10n.impCancel,
              icon: const Icon(Icons.close),
              onPressed: () => _cancel(context, ref),
            ),
        ],
      ),
      body: AsyncView(
        value: job,
        onRetry: () => ref.invalidate(importJobProvider(jobId)),
        builder: (j) => switch (j.status) {
          ImportStatus.mapping => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              MappingEditor(
                headers: j.headers,
                initial: j.mapping.isEmpty
                    ? guessMapping(j.headers)
                    : j.mapping,
                initialBranchId: j.defaultBranchId,
                submitLabel: l10n.impCheckRows(j.totalRows),
                onSubmit: (m, b) async {
                  try {
                    await ref
                        .read(importRepositoryProvider)
                        .setMapping(j.id, m, defaultBranchId: b);
                    ref.invalidate(importJobProvider(jobId));
                  } catch (e) {
                    if (context.mounted) showMessage(context, '$e');
                  }
                },
              ),
            ],
          ),
          ImportStatus.validating => _CheckRunner(
            key: ValueKey('check-${j.id}'),
            job: j,
          ),
          ImportStatus.ready => _Preview(job: j),
          ImportStatus.importing => _SaveRunner(
            key: ValueKey('save-${j.id}'),
            job: j,
          ),
          _ => _Summary(job: j),
        },
      ),
    );
  }
}

/// A step in progress with a bar and a line of text.
class _Progress extends StatelessWidget {
  const _Progress({required this.text, this.value, this.error, this.onRetry});

  final String text;
  final double? value;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          key: const Key('import-progress'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error == null) LinearProgressIndicator(value: value),
            const SizedBox(height: 16),
            Text(error ?? text, textAlign: TextAlign.center),
            if (error == null) ...[
              const SizedBox(height: 8),
              Text(
                l10n.impKeepOpen,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
            if (error != null && onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                key: const Key('import-retry'),
                onPressed: onRetry,
                child: Text(l10n.retry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// IMP-04: send the rows that have not reached the server, then check them.
/// Picks up where it stopped if the app was closed.
class _CheckRunner extends ConsumerStatefulWidget {
  const _CheckRunner({required this.job, super.key});

  final ImportJob job;

  @override
  ConsumerState<_CheckRunner> createState() => _CheckRunnerState();
}

class _CheckRunnerState extends ConsumerState<_CheckRunner> {
  String _text = '';
  double? _value;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_run);
  }

  Future<void> _run() async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(importRepositoryProvider);
    final j = widget.job;
    setState(() => _error = null);
    try {
      var staged = j.counts.staged;
      if (staged < j.totalRows) {
        var data = ref.read(importFileCacheProvider)[j.id];
        if (data == null) {
          if (j.filePath == null) throw AppException(l10n.impFileGone);
          setState(() => _text = l10n.impReading);
          final bytes = await repo.downloadFile(j.filePath!);
          data = await ref.read(spreadsheetReaderProvider)(
            SpreadsheetSource(j.fileName, bytes),
          );
          if (data.rows.length != j.totalRows) {
            throw AppException(l10n.impFileChanged);
          }
          ref.read(importFileCacheProvider)[j.id] = data;
        }
        while (staged < j.totalRows) {
          if (!mounted) return;
          setState(() {
            _text = l10n.impSending(staged, j.totalRows);
            _value = staged / j.totalRows;
          });
          final end = (staged + _stageBatch).clamp(0, j.totalRows);
          final counts = await repo.stageBatch(j.id, [
            for (var i = staged; i < end; i++) (i + 1, data.rowMap(i)),
          ]);
          staged = counts.staged;
        }
      }
      var unchecked =
          j.totalRows -
          (j.counts.valid + j.counts.invalid + j.counts.duplicate);
      do {
        if (!mounted) return;
        setState(() {
          _text = l10n.impChecking(j.totalRows - unchecked, j.totalRows);
          _value = (j.totalRows - unchecked) / j.totalRows;
        });
        unchecked = (await repo.validate(
          j.id,
          limit: _validateBatch,
        )).unchecked;
      } while (unchecked > 0);
      if (!mounted) return;
      ref.invalidate(importJobProvider(j.id));
      ref.invalidate(importJobsProvider);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) =>
      _Progress(text: _text, value: _value, error: _error, onRetry: _run);
}

/// Saving the rows, batch by batch. Picks up where it stopped.
class _SaveRunner extends ConsumerStatefulWidget {
  const _SaveRunner({required this.job, super.key});

  final ImportJob job;

  @override
  ConsumerState<_SaveRunner> createState() => _SaveRunnerState();
}

class _SaveRunnerState extends ConsumerState<_SaveRunner> {
  String _text = '';
  double? _value;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_run);
  }

  Future<void> _run() async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(importRepositoryProvider);
    final j = widget.job;
    final total = j.counts.toImport + j.counts.imported + j.counts.failed;
    setState(() => _error = null);
    try {
      var remaining = j.counts.toImport;
      do {
        if (!mounted) return;
        final done = total - remaining;
        setState(() {
          _text = l10n.impSaving(done, total);
          _value = total == 0 ? null : done / total;
        });
        remaining = await repo.commitBatch(j.id, limit: _commitBatch);
      } while (remaining > 0);
      if (!mounted) return;
      ref.invalidate(importJobProvider(j.id));
      ref.invalidate(importJobsProvider);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) =>
      _Progress(text: _text, value: _value, error: _error, onRetry: _run);
}

/// IMP-05: what would be saved, what is wrong, and possible duplicates.
class _Preview extends ConsumerStatefulWidget {
  const _Preview({required this.job});

  final ImportJob job;

  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  bool _remap = false;
  bool _starting = false;

  Future<void> _commit() async {
    final l10n = AppLocalizations.of(context);
    final c = widget.job.counts;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.impConfirmTitle(c.toImport)),
        content: Text(
          l10n.impConfirmBody(c.invalid + c.duplicate - (c.toImport - c.valid)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('import-commit-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.impSaveRecords(c.toImport)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _starting = true);
    try {
      // The first batch moves the import to "saving"; the runner does the rest.
      await ref
          .read(importRepositoryProvider)
          .commitBatch(widget.job.id, limit: _commitBatch);
      ref.invalidate(importJobProvider(widget.job.id));
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final j = widget.job;
    final c = j.counts;
    if (_remap) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          MappingEditor(
            headers: j.headers,
            initial: j.mapping,
            initialBranchId: j.defaultBranchId,
            submitLabel: l10n.impCheckAgain,
            onSubmit: (m, b) async {
              try {
                await ref
                    .read(importRepositoryProvider)
                    .setMapping(j.id, m, defaultBranchId: b);
                ref.invalidate(importJobProvider(j.id));
              } catch (e) {
                if (context.mounted) showMessage(context, '$e');
              }
            },
          ),
        ],
      );
    }
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              l10n.impPreviewSummary(c.valid, c.invalid, c.duplicate),
              key: const Key('import-preview-summary'),
            ),
          ),
          TabBar(
            isScrollable: true,
            tabs: [
              Tab(
                key: const Key('import-tab-valid'),
                text: l10n.impTabValid(c.valid),
              ),
              Tab(
                key: const Key('import-tab-invalid'),
                text: l10n.impTabInvalid(c.invalid),
              ),
              Tab(
                key: const Key('import-tab-duplicate'),
                text: l10n.impTabDuplicate(c.duplicate),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _RowList(job: j, group: ImportRowGroup.valid),
                _RowList(job: j, group: ImportRowGroup.invalid),
                _RowList(job: j, group: ImportRowGroup.duplicate),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  TextButton(
                    key: const Key('import-remap'),
                    onPressed: () => setState(() => _remap = true),
                    child: Text(l10n.impChangeColumns),
                  ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('import-commit'),
                    onPressed: c.toImport == 0 || _starting ? null : _commit,
                    child: Text(l10n.impSaveRecords(c.toImport)),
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

/// One tab of rows, 50 at a time.
class _RowList extends ConsumerStatefulWidget {
  const _RowList({required this.job, required this.group});

  final ImportJob job;
  final ImportRowGroup group;

  @override
  ConsumerState<_RowList> createState() => _RowListState();
}

class _RowListState extends ConsumerState<_RowList> {
  int _offset = 0;

  Future<void> _decide(List<int>? rows, String decision) async {
    try {
      await ref
          .read(importRepositoryProvider)
          .decide(widget.job.id, rows, decision);
      ref.invalidate(importRowsProvider);
      ref.invalidate(importJobProvider(widget.job.id));
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      importRowsProvider((widget.job.id, widget.group, _offset)),
    );
    final isDup = widget.group == ImportRowGroup.duplicate;
    return AsyncView(
      value: page,
      onRetry: () => ref.invalidate(importRowsProvider),
      builder: (p) => ListView(
        key: Key('import-rows-${widget.group.name}'),
        padding: const EdgeInsets.all(16),
        children: [
          if (p.total == 0)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.impNoRows, textAlign: TextAlign.center),
            ),
          if (isDup && p.total > 0) ...[
            Text(l10n.impDupHelp),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('dup-skip-all'),
                  onPressed: () => _decide(null, 'skip'),
                  child: Text(l10n.impSkipAll),
                ),
                OutlinedButton(
                  key: const Key('dup-import-all'),
                  onPressed: () => _decide(null, 'import'),
                  child: Text(l10n.impImportAll),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          for (final r in p.rows)
            _RowCard(row: r, group: widget.group, onDecide: _decide),
          if (p.total > 50)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  key: const Key('rows-prev'),
                  onPressed: _offset == 0
                      ? null
                      : () => setState(() => _offset -= 50),
                  child: Text(l10n.impPrevious),
                ),
                Text(
                  l10n.impShowing(
                    _offset + 1,
                    (_offset + 50).clamp(0, p.total),
                    p.total,
                  ),
                ),
                TextButton(
                  key: const Key('rows-next'),
                  onPressed: _offset + 50 >= p.total
                      ? null
                      : () => setState(() => _offset += 50),
                  child: Text(l10n.impNext),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.row,
    required this.group,
    required this.onDecide,
  });

  final ImportRowView row;
  final ImportRowGroup group;
  final Future<void> Function(List<int>? rows, String decision) onDecide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = row.name ?? row.raw.values.take(3).join(' ');
    final details = [
      if (row.fatherName != null) l10n.impFather(row.fatherName!),
      if (row.dateOfBirth != null) row.dateOfBirth!,
      if (row.mobile != null) row.mobile!,
      if (row.place != null) row.place!,
    ];
    return Card(
      key: Key('import-row-${row.rowNumber}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.impRowTitle(row.rowNumber, name),
              style: AppTheme.sectionStyle(context),
            ),
            if (details.isNotEmpty) Text(details.join(', ')),
            for (final e in row.errors)
              Text('• $e', style: TextStyle(color: theme.colorScheme.error)),
            if (row.failure != null)
              Text(
                '• ${row.failure}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            for (final w in row.warnings)
              Text('• $w', style: theme.textTheme.bodySmall),
            if (group == ImportRowGroup.duplicate) ...[
              const SizedBox(height: 6),
              if (row.dupRow != null) Text(l10n.impSameAsRow(row.dupRow!)),
              for (final d in row.duplicates)
                Text(
                  d.inScope
                      ? l10n.impSameAsRecord(
                          [
                            d.name,
                            d.branch,
                            d.mobile,
                            d.dateOfBirth,
                          ].whereType<String>().join(', '),
                        )
                      : l10n.impSameAsHidden,
                ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                key: Key('dup-${row.rowNumber}'),
                segments: [
                  ButtonSegment(
                    value: 'skip',
                    label: Text(
                      l10n.impSkip,
                      key: Key('dup-${row.rowNumber}-skip'),
                    ),
                  ),
                  ButtonSegment(
                    value: 'import',
                    label: Text(
                      l10n.impImportNew,
                      key: Key('dup-${row.rowNumber}-import'),
                    ),
                  ),
                ],
                selected: {row.decision},
                onSelectionChanged: (s) => onDecide([row.rowNumber], s.first),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// IMP-06: what was saved and what was not, with the file of rows to fix.
class _Summary extends ConsumerStatefulWidget {
  const _Summary({required this.job});

  final ImportJob job;

  @override
  ConsumerState<_Summary> createState() => _SummaryState();
}

class _SummaryState extends ConsumerState<_Summary> {
  bool _saving = false;

  Future<void> _download() async {
    final l10n = AppLocalizations.of(context);
    final j = widget.job;
    setState(() => _saving = true);
    try {
      final failed = await ref.read(importRepositoryProvider).failedRows(j.id);
      final csv = toCsv(
        [l10n.impCsvRow, ...failed.headers, l10n.impCsvReason],
        [
          for (final r in failed.rows)
            [
              '${r.rowNumber}',
              for (final h in failed.headers) r.raw[h] ?? '',
              r.reason,
            ],
        ],
      );
      final base = j.fileName.replaceAll(
        RegExp(r'\.(csv|xlsx|txt)$', caseSensitive: false),
        '',
      );
      final saved = await ref
          .read(importFileServiceProvider)
          .save('$base-not-imported.csv', Uint8List.fromList(utf8.encode(csv)));
      if (saved && mounted) {
        showMessage(context, l10n.impFailedSaved(failed.rows.length));
      }
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final j = widget.job;
    final c = j.counts;
    final notSaved = j.totalRows - c.imported;
    return ListView(
      key: const Key('import-summary'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          importStatusLabel(l10n, j.status),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                key: const Key('summary-imported'),
                leading: const Icon(Icons.check_circle_outline),
                title: Text(l10n.impSummaryImported(c.imported)),
              ),
              ListTile(
                key: const Key('summary-invalid'),
                leading: const Icon(Icons.error_outline),
                title: Text(l10n.impSummaryInvalid(c.invalid)),
              ),
              ListTile(
                key: const Key('summary-skipped'),
                leading: const Icon(Icons.content_copy),
                title: Text(l10n.impSummarySkipped(c.skipped)),
              ),
              ListTile(
                key: const Key('summary-failed'),
                leading: const Icon(Icons.report_outlined),
                title: Text(l10n.impSummaryFailed(c.failed)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (notSaved > 0) ...[
          Text(l10n.impFailedHelp),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('import-download-failed'),
            onPressed: _saving ? null : _download,
            icon: const Icon(Icons.download),
            label: Text(l10n.impDownloadFailed(notSaved)),
          ),
        ],
      ],
    );
  }
}
