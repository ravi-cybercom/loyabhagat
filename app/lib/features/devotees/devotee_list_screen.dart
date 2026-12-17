import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/devotee/devotee_models.dart';
import '../../core/devotee/devotee_providers.dart';
import '../../core/photo/photo_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart';
import '../photos/photo_widgets.dart';

/// Devotees tab (DEV-01): search within the user's areas.
class DevoteeListScreen extends ConsumerStatefulWidget {
  const DevoteeListScreen({super.key});

  static const pageSize = 50;

  @override
  ConsumerState<DevoteeListScreen> createState() => _DevoteeListScreenState();
}

class _DevoteeListScreenState extends ConsumerState<DevoteeListScreen> {
  Timer? _debounce;
  String _query = '';
  bool _deceased = false;
  bool _archived = false;
  final _items = <DevoteeSummary>[];

  /// Thumbnails for the devotees whose photo the user may see.
  final _thumbs = <String, String>{};
  int _total = 0;
  bool _loading = false;
  Object? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
        _total = 0;
      }
    });
    try {
      final page = await ref
          .read(devoteeRepositoryProvider)
          .search(
            query: _query,
            includeDeceased: _deceased,
            includeArchived: _archived,
            limit: DevoteeListScreen.pageSize,
            offset: _items.length,
          );
      if (!mounted || request != _request) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
      });
      unawaited(_loadThumbs(page.items, request));
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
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

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _query = v.trim();
      _load(reset: true);
    });
  }

  Future<void> _open(String path) async {
    await context.push<Object?>(path);
    // Anything may have changed on the profile, so start the list again.
    if (mounted) await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final permissions = ref.watch(permissionsProvider);
    final canCreate = permissions.has(Permission.devoteeCreate);
    final canArchive = permissions.has(Permission.devoteeArchive);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navDevotees)),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              key: const Key('devotee-add'),
              icon: const Icon(Icons.person_add_alt),
              label: Text(l10n.devoteeAdd),
              onPressed: () => _open('/devotees/new'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: _items.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              return _Filters(
                onQuery: _onQuery,
                deceased: _deceased,
                archived: canArchive ? _archived : null,
                total: _loading && _items.isEmpty ? null : _total,
                onDeceased: (v) {
                  _deceased = v;
                  _load(reset: true);
                },
                onArchived: (v) {
                  _archived = v;
                  _load(reset: true);
                },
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

  Widget _footer(AppLocalizations l10n) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text('$_error', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () => _load(reset: _items.isEmpty),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            _query.isEmpty ? l10n.devoteesEmpty : l10n.devoteesNoMatch,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (_items.length < _total) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: OutlinedButton(
            key: const Key('devotee-more'),
            onPressed: () => _load(reset: false),
            child: Text(l10n.loadMore),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.onQuery,
    required this.deceased,
    required this.archived,
    required this.total,
    required this.onDeceased,
    required this.onArchived,
  });

  final ValueChanged<String> onQuery;
  final bool deceased;

  /// Null when the user may not see archived records.
  final bool? archived;
  final int? total;
  final ValueChanged<bool> onDeceased;
  final ValueChanged<bool> onArchived;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('devotee-search'),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.devoteesSearch,
              border: const OutlineInputBorder(),
            ),
            onChanged: onQuery,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                key: const Key('devotee-filter-deceased'),
                label: Text(l10n.devoteesShowDeceased),
                selected: deceased,
                onSelected: onDeceased,
              ),
              if (archived != null)
                FilterChip(
                  key: const Key('devotee-filter-archived'),
                  label: Text(l10n.devoteesShowArchived),
                  selected: archived!,
                  onSelected: onArchived,
                ),
              if (total != null) Text(l10n.devoteesCount(total!)),
            ],
          ),
        ],
      ),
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
    final details = [
      d.code,
      if (d.age != null) l10n.devoteeAgeYears(d.age!),
      if (d.branchName != null) d.branchName!,
      if (d.primaryMobile != null) formatPhone(d.primaryMobile!),
    ];
    return ListTile(
      key: Key('devotee-${d.id}'),
      leading: PhotoAvatar(
        key: Key('devotee-avatar-${d.id}'),
        path: thumbPath,
        fallback: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        ),
      ),
      title: Text(name),
      subtitle: Text(details.join(' · ')),
      trailing: d.isArchived
          ? Chip(label: Text(l10n.devoteeArchived))
          : d.isDeceased
          ? Chip(
              key: Key('devotee-deceased-${d.id}'),
              label: Text(l10n.devoteeDeceased),
            )
          : null,
      onTap: onTap,
    );
  }
}
