import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/devotee/devotee_search.dart';
import '../../core/geo/geo_models.dart';
import '../../core/geo/geo_providers.dart';
import '../../core/photo/photo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../addresses/address_labels.dart';
import '../geography/geo_widgets.dart';
import '../photos/photo_widgets.dart';
import 'devotee_filter_screen.dart';
import 'devotee_labels.dart';
import 'devotee_table.dart';
import '../../shared/register_number.dart';
import '../../app/theme.dart';
import '../../shared/ui.dart';
import '../../shared/async_view.dart';
import '../../shared/layout.dart';

/// Devotees tab (DEV-01): search within the user's areas by name, code,
/// phone or email, with the filters of DEV-02 and saved filters.
///
/// The dashboard (DASH-03) opens it with [initialFilters] and a [title] that
/// says which count was tapped.
class DevoteeListScreen extends ConsumerStatefulWidget {
  const DevoteeListScreen({this.initialFilters, this.title, super.key});

  final DevoteeFilters? initialFilters;
  final String? title;

  static const pageSize = 50;

  @override
  ConsumerState<DevoteeListScreen> createState() => _DevoteeListScreenState();
}

class _DevoteeListScreenState extends ConsumerState<DevoteeListScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  late DevoteeFilters _filters =
      widget.initialFilters ?? const DevoteeFilters();
  final _items = <DevoteeSummary>[];

  /// Thumbnails for the devotees whose photo the user may see.
  final _thumbs = <String, String>{};
  Map<String, dynamic>? _next;
  int _total = 0;
  bool _loading = false;
  Object? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _search.text = _filters.query;
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _thumbs.clear();
        _next = null;
        _total = 0;
      }
    });
    try {
      final page = await ref
          .read(devoteeRepositoryProvider)
          .find(
            _filters,
            after: reset ? null : _next,
            limit: DevoteeListScreen.pageSize,
          );
      if (!mounted || request != _request) return;
      setState(() {
        _items.addAll(page.items);
        _next = page.next;
        if (page.total != null) _total = page.total!;
      });
      unawaited(_loadThumbs(page.items, request));
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// Loads as many devotees as are shown and swaps them in once they are all
  /// here, so the list keeps its place.
  Future<void> _refresh() async {
    if (_items.isEmpty) return _load(reset: true);
    final request = ++_request;
    final items = <DevoteeSummary>[];
    Map<String, dynamic>? next;
    var total = _total;
    try {
      do {
        final page = await ref
            .read(devoteeRepositoryProvider)
            .find(_filters, after: next, limit: DevoteeListScreen.pageSize);
        if (!mounted || request != _request) return;
        items.addAll(page.items);
        next = page.next;
        if (page.total != null) total = page.total!;
      } while (next != null && items.length < _items.length);
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() => _loading = false);
      showMessage(context, '$e');
      return;
    }
    setState(() {
      _items
        ..clear()
        ..addAll(items);
      _next = next;
      _total = total;
      _loading = false;
      _error = null;
    });
    unawaited(_loadThumbs(items, request));
  }

  Future<void> _loadThumbs(List<DevoteeSummary> items, int request) async {
    try {
      final thumbs = await ref.read(photoRepositoryProvider).thumbs([
        for (final d in items) d.id,
      ]);
      if (!mounted || request != _request) return;
      setState(() => _thumbs.addAll(thumbs));
    } catch (_) {
      // The list still works with initials.
    }
  }

  void _setFilters(DevoteeFilters f) {
    _debounce?.cancel();
    _filters = f;
    if (_search.text.trim() != f.query) _search.text = f.query;
    _load(reset: true);
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _filters = _filters.copyWith(query: v.trim());
      _load(reset: true);
    });
  }

  Future<void> _open(String path) async {
    await context.push<Object?>(path);
    // Anything may have changed on the profile: bring what is shown up to
    // date, without losing the user's place in the list.
    if (mounted) await _refresh();
  }

  Future<void> _openFilters() async {
    final f = await showDevoteeFilters(
      context,
      _filters.copyWith(query: _search.text.trim()),
    );
    if (f != null && mounted) _setFilters(f);
  }

  Future<void> _openSaved() async {
    final picked = await showSheet<Object>(
      context,
      builder: (_) => const _SavedFiltersSheet(),
    );
    if (!mounted || picked == null) return;
    if (picked is SavedFilter) {
      await _applySaved(picked);
    } else {
      await _saveCurrent();
    }
  }

  Future<void> _applySaved(SavedFilter s) async {
    var f = s.filters;
    if (f.placeId != null) {
      final lang = languageOf(context);
      try {
        final crumbs = await ref
            .read(geoRepositoryProvider)
            .ancestors(f.placeId!);
        f = f.copyWith(
          placeName: crumbs.reversed
              .map((c) => localName(c.name, c.nameGu, lang))
              .join(', '),
        );
      } catch (_) {
        // The chip falls back to the word "Place".
      }
    }
    if (mounted) _setFilters(f);
  }

  Future<void> _saveCurrent() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final current = _filters.copyWith(query: _search.text.trim());
    if (current.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.savedFilterNothing)));
      return;
    }
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _SaveFilterDialog(),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      await ref
          .read(devoteeRepositoryProvider)
          .saveFilter(name.trim(), current);
      ref.invalidate(savedFiltersProvider);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.savedFilterSaved(name.trim()))),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final permissions = ref.watch(permissionsProvider);
    final canCreate = permissions.has(Permission.devoteeCreate);
    final canArchive = permissions.has(Permission.devoteeArchive);

    return PageScaffold(
      title: widget.title ?? l10n.navDevotees,
      actions: [
        IconButton(
          key: const Key('devotee-saved'),
          icon: const Icon(Icons.bookmarks_outlined),
          tooltip: l10n.savedFilters,
          onPressed: _openSaved,
        ),
      ],
      action: canCreate
          ? PageAction(
              key: const Key('devotee-add'),
              icon: Icons.person_add_alt,
              label: l10n.devoteeAdd,
              onPressed: () => _open('/devotees/new'),
            )
          : null,
      body: isWide(context)
          ? _table(context, canArchive: canArchive, permissions: permissions)
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _items.length + 2,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return _Filters(
                      controller: _search,
                      filters: _filters,
                      canArchive: canArchive,
                      total: _loading && _items.isEmpty ? null : _total,
                      onQuery: _onQuery,
                      onChanged: _setFilters,
                      onOpenFilters: _openFilters,
                    );
                  }
                  if (i == _items.length + 1) return _footer(l10n);
                  final d = _items[i - 1];
                  return _DevoteeTile(
                    devotee: d,
                    thumbPath: _thumbs[d.id],
                    onTap: () => _open('/devotees/${d.id}'),
                  );
                },
              ),
            ),
    );
  }

  /// The computer layout: the filters stay in place above a table that
  /// scrolls and loads more by itself.
  Widget _table(
    BuildContext context, {
    required bool canArchive,
    required PermissionSet permissions,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Filters(
        controller: _search,
        filters: _filters,
        canArchive: canArchive,
        total: _loading && _items.isEmpty ? null : _total,
        onQuery: _onQuery,
        onChanged: _setFilters,
        onOpenFilters: _openFilters,
      ),
      const SizedBox(height: AppSpace.md),
      Expanded(
        child: _items.isEmpty
            ? Align(
                alignment: Alignment.topCenter,
                child: _footer(AppLocalizations.of(context)),
              )
            : NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (_next != null &&
                      !_loading &&
                      _error == null &&
                      n.metrics.extentAfter < 400) {
                    unawaited(_load(reset: false));
                  }
                  return false;
                },
                child: DevoteeTable(
                  items: _items,
                  thumbs: _thumbs,
                  onOpen: (d) => _open('/devotees/${d.id}'),
                  onEdit: permissions.has(Permission.devoteeUpdate)
                      ? (d) => _open('/devotees/${d.id}/edit')
                      : null,
                  footer: _footer(AppLocalizations.of(context)),
                ),
              ),
      ),
      const SizedBox(height: AppSpace.lg),
    ],
  );

  Widget _footer(AppLocalizations l10n) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: DelayedSpinner()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Card(
          child: ErrorRow(
            '$_error',
            onRetry: () => _load(reset: _items.isEmpty),
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 48),
        child: EmptyState(
          icon: _filters.isEmpty ? Icons.people_outline : Icons.search_off,
          text: _filters.isEmpty ? l10n.devoteesEmpty : l10n.devoteesNoMatch,
        ),
      );
    }
    if (_next != null) {
      return LoadMoreButton(
        key: const Key('devotee-more'),
        onPressed: () => _load(reset: false),
      );
    }
    return const SizedBox.shrink();
  }
}

class _Filters extends ConsumerWidget {
  const _Filters({
    required this.controller,
    required this.filters,
    required this.canArchive,
    required this.total,
    required this.onQuery,
    required this.onChanged,
    required this.onOpenFilters,
  });

  final TextEditingController controller;
  final DevoteeFilters filters;
  final bool canArchive;
  final int? total;
  final ValueChanged<String> onQuery;
  final ValueChanged<DevoteeFilters> onChanged;
  final VoidCallback onOpenFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final f = filters;
    final count = f.screenCount;
    final branches = f.branchIds.isEmpty
        ? const <BranchOption>[]
        : ref.watch(myBranchesProvider).value ?? const <BranchOption>[];
    final lang = languageOf(context);

    String many(String label, Set<String> values) => values.length == 1
        ? '$label: ${values.first}'
        : l10n.searchChipCount(label, values.length);

    final active = <(String, String, DevoteeFilters)>[
      if (f.gender != null)
        (
          'gender',
          genderLabel(l10n, f.gender) ?? f.gender!,
          f.copyWith(gender: null),
        ),
      if (f.ageMin != null || f.ageMax != null)
        (
          'age',
          f.ageMin != null && f.ageMax != null
              ? l10n.searchAgeRange(f.ageMin!, f.ageMax!)
              : f.ageMin != null
              ? l10n.searchAgeFrom(f.ageMin!)
              : l10n.searchAgeTo(f.ageMax!),
          f.copyWith(ageMin: null, ageMax: null),
        ),
      if (f.branchIds.isNotEmpty)
        (
          'branches',
          f.branchIds.length == 1 && branches.isNotEmpty
              ? branches
                        .where((b) => b.id == f.branchIds.first)
                        .map((b) => localName(b.name, b.nameGu, lang))
                        .firstOrNull ??
                    l10n.searchChipCount(l10n.searchBranches, 1)
              : l10n.searchChipCount(l10n.searchBranches, f.branchIds.length),
          f.copyWith(branchIds: const {}),
        ),
      if (f.placeId != null)
        (
          'place',
          f.placeName ?? l10n.searchPlace,
          f.copyWith(placeId: null, placeName: null, addressTypes: const {}),
        ),
      if (f.livingAway != null)
        (
          'away',
          f.livingAway! ? l10n.searchAwayYes : l10n.searchAwayNo,
          f.copyWith(livingAway: null),
        ),
      if (f.bloodGroups.isNotEmpty)
        (
          'blood',
          many(l10n.devoteeBloodGroup, f.bloodGroups),
          f.copyWith(bloodGroups: const {}),
        ),
      if (f.languages.isNotEmpty)
        (
          'languages',
          l10n.searchChipCount(l10n.searchLanguages, f.languages.length),
          f.copyWith(languages: const {}),
        ),
      if (f.santIds.isNotEmpty)
        (
          'sants',
          l10n.searchChipCount(l10n.searchSants, f.santIds.length),
          f.copyWith(santIds: const {}),
        ),
      if (f.sevaTypeIds.isNotEmpty)
        (
          'sevas',
          l10n.searchChipCount(l10n.searchSevas, f.sevaTypeIds.length),
          f.copyWith(sevaTypeIds: const {}),
        ),
      if (f.categoryIds.isNotEmpty)
        (
          'categories',
          l10n.searchChipCount(l10n.searchCategories, f.categoryIds.length),
          f.copyWith(categoryIds: const {}),
        ),
      if (f.association.isNotEmpty)
        (
          'association',
          l10n.searchChipCount(l10n.searchAssociation, f.association.length),
          f.copyWith(association: const {}),
        ),
      if (f.ownership.isNotEmpty)
        (
          'ownership',
          f.ownership.length == 1
              ? ownershipLabel(
                  l10n,
                  HouseOwnership.fromCode(f.ownership.first)!,
                )
              : l10n.searchChipCount(l10n.searchOwnership, f.ownership.length),
          f.copyWith(ownership: const {}),
        ),
      if (f.outsideHomeCity != null)
        (
          'outside',
          f.outsideHomeCity! ? l10n.searchOutsideYes : l10n.searchOutsideNo,
          f.copyWith(outsideHomeCity: null),
        ),
    ];

    final search = SearchField(
      key: const Key('devotee-search'),
      controller: controller,
      hint: l10n.devoteesSearch,
      onChanged: onQuery,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        spacing: AppSpace.md,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isWide(context)) search,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (isWide(context)) SizedBox(width: 360, child: search),
              ActionChip(
                key: const Key('devotee-filters'),
                avatar: const Icon(Icons.tune, size: 18),
                label: Text(
                  count == 0
                      ? l10n.searchFilters
                      : '${l10n.searchFilters} ($count)',
                ),
                onPressed: onOpenFilters,
              ),
              FilterChip(
                key: const Key('devotee-filter-deceased'),
                label: Text(l10n.devoteesShowDeceased),
                selected: f.life != LifeFilter.alive,
                onSelected: (v) => onChanged(
                  f.copyWith(life: v ? LifeFilter.any : LifeFilter.alive),
                ),
              ),
              if (canArchive)
                FilterChip(
                  key: const Key('devotee-filter-archived'),
                  label: Text(l10n.devoteesShowArchived),
                  selected: f.archived,
                  onSelected: (v) => onChanged(f.copyWith(archived: v)),
                ),
              for (final (kind, text, without) in active)
                InputChip(
                  key: Key('devotee-active-$kind'),
                  label: Text(text),
                  deleteIcon: const Icon(Icons.close, size: 18),
                  onDeleted: () => onChanged(without),
                ),
            ],
          ),
          if (total != null)
            Text(
              l10n.devoteesCount(total!),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// The user's saved filters. Pops a [SavedFilter] to apply it, or the string
/// 'save' to save the current search.
class _SavedFiltersSheet extends ConsumerWidget {
  const _SavedFiltersSheet();

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    SavedFilter s,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(devoteeRepositoryProvider).deleteSavedFilter(s.id);
      ref.invalidate(savedFiltersProvider);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.savedFilterDeleted(s.name))),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(savedFiltersProvider);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              l10n.savedFilters,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            key: const Key('saved-filter-save'),
            leading: const Icon(Icons.bookmark_add_outlined),
            title: Text(l10n.savedFilterSave),
            onTap: () => Navigator.of(context).pop('save'),
          ),
          const Divider(),
          Flexible(
            child: saved.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => ErrorRow(
                '$e',
                onRetry: () => ref.invalidate(savedFiltersProvider),
              ),
              data: (list) => list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l10n.savedFiltersEmpty,
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final s in list)
                          ListTile(
                            key: Key('saved-filter-${s.id}'),
                            leading: const Icon(Icons.bookmark_outline),
                            title: Text(s.name),
                            trailing: IconButton(
                              key: Key('saved-filter-delete-${s.id}'),
                              icon: const Icon(Icons.delete_outline),
                              tooltip: l10n.remove,
                              onPressed: () => _delete(context, ref, s),
                            ),
                            onTap: () => Navigator.of(context).pop(s),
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

class _SaveFilterDialog extends StatefulWidget {
  const _SaveFilterDialog();

  @override
  State<_SaveFilterDialog> createState() => _SaveFilterDialogState();
}

class _SaveFilterDialogState extends State<_SaveFilterDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.savedFilterSave),
      content: TextField(
        key: const Key('saved-filter-name'),
        controller: _name,
        autofocus: true,
        maxLength: 60,
        decoration: InputDecoration(labelText: l10n.savedFilterName),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('saved-filter-confirm'),
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _DevoteeTile extends StatelessWidget {
  const _DevoteeTile({
    required this.devotee,
    required this.onTap,
    this.thumbPath,
  });

  final DevoteeSummary devotee;
  final VoidCallback onTap;
  final String? thumbPath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final d = devotee;
    final gu = languageOf(context) == 'gu';
    final name = gu && (d.fullNameGu?.isNotEmpty ?? false)
        ? d.fullNameGu!
        : d.fullName;
    final where = [
      if (d.branchName != null)
        localName(d.branchName!, d.branchNameGu, gu ? 'gu' : 'en'),
      if (d.place != null) localName(d.place!, d.placeGu, gu ? 'gu' : 'en'),
    ];
    final more = [
      if (d.primaryMobile != null) formatPhone(d.primaryMobile!),
      if (d.age != null) l10n.devoteeAgeYears(d.age!),
    ];
    return ListTile(
      key: Key('devotee-${d.id}'),
      leading: PhotoAvatar(
        key: Key('devotee-avatar-${d.id}'),
        path: thumbPath,
        name: name,
        deceased: d.isDeceased,
      ),
      title: Text(name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RegisterLine(code: d.code, details: where.join(', ')),
          if (more.isNotEmpty) Text(more.join(', ')),
          PillRow([
            if (d.isArchived)
              StatusPill(l10n.devoteeArchived, tone: PillTone.warning),
            if (d.isDeceased)
              StatusPill(
                key: Key('devotee-deceased-${d.id}'),
                l10n.devoteeDeceased,
              ),
            if (d.livingAway)
              StatusPill(l10n.searchLivingAway, icon: Icons.flight_takeoff),
          ]),
        ],
      ),
      onTap: onTap,
    );
  }
}
