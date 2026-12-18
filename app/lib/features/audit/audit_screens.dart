import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_providers.dart';
import '../../core/audit/audit_models.dart';
import '../../core/audit/audit_providers.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart';

String auditActionLabel(AppLocalizations l10n, String action) =>
    switch (action) {
      'insert' => l10n.auditActInsert,
      'update' => l10n.auditActUpdate,
      'delete' => l10n.auditActDelete,
      'login' => l10n.auditActLogin,
      'logout' => l10n.auditActLogout,
      'invite' => l10n.auditActInvite,
      'mfa_reset' => l10n.auditActMfaReset,
      'setting_changed' => l10n.auditActSettingChanged,
      'consent_published' => l10n.auditActConsentPublished,
      'import_started' => l10n.auditActImportStarted,
      'import_committing' => l10n.auditActImportCommitting,
      'imported' => l10n.auditActImported,
      'import_finished' => l10n.auditActImportFinished,
      'import_cancelled' => l10n.auditActImportCancelled,
      'bootstrap_admin' => l10n.auditActBootstrapAdmin,
      _ => humanize(action),
    };

/// A readable name for a logged table, for example "Address" for
/// `core.devotee_address`.
String auditTableLabel(AppLocalizations l10n, String table) =>
    switch (table.split('.').last) {
      'devotee' => l10n.auditTabDevotee,
      'devotee_contact' => l10n.auditTabContact,
      'devotee_address' => l10n.auditTabAddress,
      'devotee_photo' => l10n.auditTabPhoto,
      'family' || 'family_membership' => l10n.auditTabFamily,
      'devotee_relationship' => l10n.auditTabRelationship,
      'admin_note' => l10n.auditTabNote,
      'category' || 'devotee_category_assignment' => l10n.auditTabCategory,
      'branch' || 'devotee_branch_assignment' => l10n.auditTabBranch,
      'app_user' ||
      'user_role' ||
      'user_permission' ||
      'user_geo_scope' => l10n.auditTabUser,
      'role' || 'role_permission' => l10n.auditTabRole,
      'change_request' => l10n.auditTabRequest,
      final t => humanize(t),
    };

/// `house_ownership` → "House ownership".
String humanize(String code) {
  final words = code.replaceAll('_', ' ').trim();
  if (words.isEmpty) return code;
  return words[0].toUpperCase() + words.substring(1);
}

String _value(AppLocalizations l10n, Object? v) {
  if (v == null || v == '') return l10n.auditEmptyValue;
  if (v is String) return v;
  if (v is num || v is bool) return '$v';
  return jsonEncode(v);
}

/// The title of an entry: the action and, for record changes, the kind of
/// record.
String auditEntryTitle(AppLocalizations l10n, AuditEntry e) {
  final action = auditActionLabel(l10n, e.action);
  final table = e.tableName;
  if (table == null ||
      !const {'insert', 'update', 'delete'}.contains(e.action)) {
    return action;
  }
  return '$action: ${auditTableLabel(l10n, table)}';
}

/// Loads pages of entries one after another.
class _Pager {
  _Pager(this.load);

  final Future<AuditPage> Function(int? beforeId) load;
  final entries = <AuditEntry>[];
  int? next;
  bool done = false;
  bool busy = false;
  Object? error;

  Future<void> more() async {
    if (busy || done) return;
    busy = true;
    error = null;
    try {
      final page = await load(next);
      entries.addAll(page.entries);
      next = page.nextBefore;
      done = next == null;
    } on Object catch (e) {
      error = e;
    } finally {
      busy = false;
    }
  }
}

/// The list of entries with a "Show older" row; shared by the log and the
/// history.
class _EntryList extends StatelessWidget {
  const _EntryList({
    required this.pager,
    required this.empty,
    required this.onMore,
    required this.onRefresh,
    required this.onTap,
    required this.showDevotee,
  });

  final _Pager pager;
  final String empty;
  final VoidCallback onMore;
  final Future<void> Function() onRefresh;
  final void Function(AuditEntry) onTap;
  final bool showDevotee;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (pager.entries.isEmpty) {
      if (pager.busy) return const Center(child: CircularProgressIndicator());
      if (pager.error != null) {
        return AsyncView<void>(
          value: AsyncError(pager.error!, StackTrace.empty),
          onRetry: onMore,
          builder: (_) => const SizedBox.shrink(),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(empty, textAlign: TextAlign.center),
        ),
      );
    }
    final when = DateFormat.yMMMd(languageOf(context)).add_jm();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        itemCount: pager.entries.length + (pager.done ? 0 : 1),
        itemBuilder: (context, i) {
          if (i == pager.entries.length) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: pager.busy
                    ? const CircularProgressIndicator()
                    : Column(
                        children: [
                          if (pager.error != null) Text('${pager.error}'),
                          TextButton(
                            key: const Key('audit-more'),
                            onPressed: onMore,
                            child: Text(
                              pager.error != null
                                  ? l10n.retry
                                  : l10n.auditLoadMore,
                            ),
                          ),
                        ],
                      ),
              ),
            );
          }
          final e = pager.entries[i];
          final changes = e.action == 'update'
              ? e.changes
              : const <FieldChange>[];
          return ListTile(
            key: Key('audit-entry-${e.id}'),
            leading: Icon(_icon(e.action)),
            title: Text(auditEntryTitle(l10n, e)),
            subtitle: Text(
              [
                if (showDevotee && e.devoteeName != null)
                  [
                    e.devoteeName,
                    e.devoteeCode,
                  ].whereType<String>().join(' · '),
                if (changes.isNotEmpty)
                  changes.map((c) => humanize(c.field)).join(', '),
                l10n.auditByAt(
                  e.actorName ?? l10n.auditSystem,
                  when.format(e.at),
                ),
              ].join('\n'),
            ),
            isThreeLine:
                (showDevotee && e.devoteeName != null) || changes.isNotEmpty,
            onTap: () => onTap(e),
          );
        },
      ),
    );
  }

  static IconData _icon(String action) => switch (action) {
    'insert' => Icons.add_circle_outline,
    'update' => Icons.edit_outlined,
    'delete' => Icons.remove_circle_outline,
    'login' || 'logout' => Icons.login,
    'setting_changed' || 'consent_published' => Icons.settings_outlined,
    _ when action.startsWith('import') => Icons.upload_file,
    _ => Icons.history,
  };
}

/// The details of one entry: every field with its old and new value.
Future<void> showAuditEntry(
  BuildContext context,
  AuditEntry e, {
  void Function(AuditEntry)? onOnlyPerson,
}) {
  final l10n = AppLocalizations.of(context);
  final when = DateFormat.yMMMd(languageOf(context)).add_jm();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      final changes = e.changes;
      final theme = Theme.of(sheet);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          key: const Key('audit-entry-sheet'),
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(auditEntryTitle(l10n, e), style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              l10n.auditByAt(
                e.actorName ?? l10n.auditSystem,
                when.format(e.at),
              ),
            ),
            if (e.devoteeName != null)
              Text(
                [e.devoteeName, e.devoteeCode].whereType<String>().join(' · '),
              ),
            const SizedBox(height: 12),
            if (changes.isEmpty && (e.context == null || e.context!.isEmpty))
              Text(l10n.auditNoDetails),
            for (final c in changes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(humanize(c.field), style: theme.textTheme.labelLarge),
                    if (e.action == 'update')
                      Text(
                        '${_value(l10n, c.before)}  →  ${_value(l10n, c.after)}',
                      )
                    else
                      Text(_value(l10n, c.before ?? c.after)),
                  ],
                ),
              ),
            if (e.context != null && e.context!.isNotEmpty) ...[
              const Divider(),
              for (final entry in e.context!.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${humanize(entry.key)}: ${_value(l10n, entry.value)}',
                  ),
                ),
            ],
            const SizedBox(height: 12),
            if (onOnlyPerson != null && e.actorId != null)
              OutlinedButton.icon(
                key: const Key('audit-only-person'),
                onPressed: () {
                  Navigator.pop(sheet);
                  onOnlyPerson(e);
                },
                icon: const Icon(Icons.person_search_outlined),
                label: Text(l10n.auditOnlyPerson),
              ),
            if (e.devoteeId != null && onOnlyPerson != null)
              TextButton.icon(
                key: const Key('audit-open-devotee'),
                onPressed: () {
                  Navigator.pop(sheet);
                  context.go('/devotees/${e.devoteeId}');
                },
                icon: const Icon(Icons.person_outline),
                label: Text(l10n.auditOpenDevotee),
              ),
          ],
        ),
      );
    },
  );
}

// =============================================================================
// ADM-09: the activity log
// =============================================================================

class ActivityLogScreen extends ConsumerStatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  ConsumerState<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends ConsumerState<ActivityLogScreen> {
  AuditFilters _filters = const AuditFilters();
  late _Pager _pager = _newPager();

  _Pager _newPager() {
    final filters = _filters;
    return _Pager(
      (before) =>
          ref.read(auditRepositoryProvider).list(filters, beforeId: before),
    );
  }

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    final pager = _pager;
    final started = pager.more();
    setState(() {});
    await started;
    if (mounted && identical(pager, _pager)) setState(() {});
  }

  Future<void> _reload() {
    setState(() => _pager = _newPager());
    return _more();
  }

  Future<void> _setFilters(AuditFilters f) async {
    if (f == _filters) return;
    _filters = f;
    await _reload();
  }

  Future<void> _editFilters() async {
    final f = await showModalBottomSheet<AuditFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(start: _filters),
    );
    if (f != null && mounted) await _setFilters(f);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _filters.count;
    return Scaffold(
      key: const Key('activity-log'),
      appBar: AppBar(
        title: Text(l10n.auditTitle),
        actions: [
          IconButton(
            key: const Key('audit-filters'),
            tooltip: l10n.auditFilters,
            icon: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.filter_list),
            ),
            onPressed: _editFilters,
          ),
        ],
      ),
      body: _EntryList(
        pager: _pager,
        empty: count > 0 ? l10n.auditNoneFiltered : l10n.auditNone,
        onMore: _more,
        onRefresh: _reload,
        showDevotee: true,
        onTap: (e) => showAuditEntry(
          context,
          e,
          onOnlyPerson: (e) => _setFilters(
            AuditFilters(actorId: e.actorId, actorName: e.actorName),
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.start});

  final AuditFilters start;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late String? _actorId = widget.start.actorId;
  late String? _actorName = widget.start.actorName;
  late String? _action = widget.start.action;
  late String? _table = widget.start.tableName;
  late final _record = TextEditingController(text: widget.start.recordId ?? '');
  late DateTimeRange? _dates =
      widget.start.from != null && widget.start.to != null
      ? DateTimeRange(start: widget.start.from!, end: widget.start.to!)
      : null;

  @override
  void dispose() {
    _record.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _dates,
    );
    if (picked != null) setState(() => _dates = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final canListUsers = ref
        .watch(permissionsProvider)
        .has(Permission.userManage);
    final users = canListUsers ? ref.watch(adminUsersProvider).value : null;
    final dateFormat = DateFormat.yMMMd(lang);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.auditFilters,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (users != null)
              DropdownButtonFormField<String?>(
                key: const Key('audit-filter-person'),
                initialValue: users.any((u) => u.userId == _actorId)
                    ? _actorId
                    : null,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.auditFilterPerson),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(l10n.auditFilterAnyone),
                  ),
                  for (final u in users)
                    DropdownMenuItem(
                      value: u.userId,
                      child: Text(u.displayName ?? u.email ?? u.userId),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _actorId = v;
                  final u = users.where((u) => u.userId == v).firstOrNull;
                  _actorName = u?.displayName ?? u?.email;
                }),
              )
            else if (_actorId != null)
              InputChip(
                key: const Key('audit-filter-person-chip'),
                label: Text(_actorName ?? l10n.auditFilterPerson),
                onDeleted: () => setState(() {
                  _actorId = null;
                  _actorName = null;
                }),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: const Key('audit-filter-action'),
              initialValue: _action,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.auditFilterAction),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(l10n.auditFilterAnyAction),
                ),
                for (final a in auditActions)
                  DropdownMenuItem(
                    value: a,
                    child: Text(auditActionLabel(l10n, a)),
                  ),
              ],
              onChanged: (v) => setState(() => _action = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: const Key('audit-filter-table'),
              initialValue: _table,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.auditFilterTable),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(l10n.auditFilterAnyTable),
                ),
                for (final t in auditTables)
                  DropdownMenuItem(
                    value: t,
                    child: Text(
                      '${auditTableLabel(l10n, t)} (${t.split('.').last})',
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _table = v),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('audit-filter-record'),
              controller: _record,
              decoration: InputDecoration(labelText: l10n.auditFilterRecord),
            ),
            const SizedBox(height: 4),
            ListTile(
              key: const Key('audit-filter-dates'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.date_range),
              title: Text(l10n.auditFilterDates),
              subtitle: Text(
                _dates == null
                    ? l10n.auditFilterAnyDate
                    : '${dateFormat.format(_dates!.start)} – ${dateFormat.format(_dates!.end)}',
              ),
              trailing: _dates == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: l10n.auditFilterClear,
                      onPressed: () => setState(() => _dates = null),
                    ),
              onTap: _pickDates,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  key: const Key('audit-filter-clear'),
                  onPressed: () => Navigator.pop(context, const AuditFilters()),
                  child: Text(l10n.auditFilterClear),
                ),
                const Spacer(),
                FilledButton(
                  key: const Key('audit-filter-show'),
                  onPressed: () => Navigator.pop(
                    context,
                    AuditFilters(
                      actorId: _actorId,
                      actorName: _actorName,
                      action: _action,
                      tableName: _table,
                      recordId: _record.text.trim().isEmpty
                          ? null
                          : _record.text.trim(),
                      from: _dates?.start,
                      to: _dates?.end,
                    ),
                  ),
                  child: Text(l10n.auditFilterShow),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// DEV-12: one devotee's history
// =============================================================================

class DevoteeHistoryScreen extends ConsumerStatefulWidget {
  const DevoteeHistoryScreen({required this.devoteeId, super.key});

  final String devoteeId;

  @override
  ConsumerState<DevoteeHistoryScreen> createState() =>
      _DevoteeHistoryScreenState();
}

class _DevoteeHistoryScreenState extends ConsumerState<DevoteeHistoryScreen> {
  late _Pager _pager = _newPager();

  _Pager _newPager() => _Pager(
    (before) => ref
        .read(auditRepositoryProvider)
        .devoteeHistory(widget.devoteeId, beforeId: before),
  );

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    final pager = _pager;
    final started = pager.more();
    setState(() {});
    await started;
    if (mounted && identical(pager, _pager)) setState(() {});
  }

  Future<void> _reload() {
    setState(() => _pager = _newPager());
    return _more();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      key: const Key('devotee-history'),
      appBar: AppBar(title: Text(l10n.histTitle)),
      body: _EntryList(
        pager: _pager,
        empty: l10n.histNone,
        onMore: _more,
        onRefresh: _reload,
        showDevotee: false,
        onTap: (e) => showAuditEntry(context, e),
      ),
    );
  }
}
