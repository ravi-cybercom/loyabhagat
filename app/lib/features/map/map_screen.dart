import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/devotee/devotee_search.dart';
import '../../core/map/map_config.dart';
import '../../core/map/map_models.dart';
import '../../core/map/map_point.dart';
import '../../core/map/map_providers.dart';
import '../../core/settings/settings_models.dart';
import '../../core/settings/settings_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../addresses/address_labels.dart';
import '../devotees/devotee_filter_screen.dart';
import 'devotee_map.dart';
import 'map_card_sheet.dart';

/// Where the map opens when the setting cannot be read: Gujarat, where most
/// devotees live. Admins change it in App settings (ADM-10).
const mapStartView = defaultMapStart;

/// How many filters are set, for the badge on the filter button.
int mapFilterCount(DevoteeFilters f) =>
    f.screenCount +
    (f.query.trim().isNotEmpty ? 1 : 0) +
    (f.life != LifeFilter.alive ? 1 : 0) +
    (f.archived ? 1 : 0) +
    (f.placeId == null && f.addressTypes.isNotEmpty ? 1 : 0);

/// MAP-01: devotee addresses on a map, with filters (MAP-02) and a summary
/// card for each pin (MAP-03). The database decides which pins come back.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _map = DevoteeMapController();
  DevoteeFilters _filters = const DevoteeFilters();
  MapBounds? _bounds;
  Timer? _wait;
  int _request = 0;
  bool _loading = false;
  Object? _error;
  MapPointsResult? _data;

  @override
  void dispose() {
    _wait?.cancel();
    _map.dispose();
    super.dispose();
  }

  void _onIdle(MapBounds bounds) {
    if (bounds == _bounds && _data != null) return;
    _bounds = bounds;
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _load() async {
    final bounds = _bounds;
    if (bounds == null) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref
          .read(mapRepositoryProvider)
          .points(bounds, _filters);
      if (!mounted || request != _request) return;
      _map.show(data);
      setState(() {
        _data = data;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _editFilters() async {
    final f = await showDevoteeFilters(context, _filters, forMap: true);
    if (f == null || !mounted) return;
    setState(() => _filters = f);
    await _load();
  }

  /// Read once: moving the camera after the map has opened would undo what
  /// the user did.
  MapView? get _startView =>
      _start ??= switch (ref.watch(appSettingsProvider)) {
        AsyncValue(:final value?) => value.mapStart,
        AsyncValue(hasError: true) => mapStartView,
        _ => null,
      };
  MapView? _start;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final build = ref.watch(devoteeMapBuilderProvider);
    final count = mapFilterCount(_filters);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navMap),
        actions: [
          IconButton(
            key: const Key('map-filters'),
            tooltip: l10n.searchFilters,
            icon: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.filter_list),
            ),
            onPressed: _editFilters,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: _startView == null
                ? const Center(child: CircularProgressIndicator())
                : build(
                    initial: _startView!,
                    controller: _map,
                    onIdle: _onIdle,
                    onPinTap: (pin) => showMapCard(context, pin.addressId),
                  ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Center(child: _status(context, l10n)),
          ),
          Positioned(
            right: 12,
            bottom: 28,
            child: _Legend(types: _shownTypes()),
          ),
        ],
      ),
    );
  }

  /// The address types being drawn, for the legend.
  List<AddressType> _shownTypes() {
    final codes = _filters.addressTypes.isEmpty
        ? const {'current_residential', 'temporary'}
        : _filters.addressTypes;
    return [
      for (final t in AddressType.values)
        if (codes.contains(t.code)) t,
    ];
  }

  Widget _status(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final data = _data;
    Widget pill(Widget child, {Key? key}) => Material(
      key: key,
      elevation: 2,
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: child,
      ),
    );
    if (_error != null) {
      return pill(
        key: const Key('map-error'),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text('$_error')),
            TextButton(onPressed: _load, child: Text(l10n.retry)),
          ],
        ),
      );
    }
    if (data == null) {
      return _loading
          ? pill(
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : const SizedBox.shrink();
    }
    final text = data.total == 0
        ? l10n.mapNone
        : data.grouped
        ? l10n.mapGrouped(data.total)
        : l10n.mapPins(data.total);
    return pill(
      key: const Key('map-status'),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_loading) ...[
            const SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(text, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.types});

  final List<AddressType> types;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Material(
      key: const Key('map-legend'),
      elevation: 2,
      color: theme.colorScheme.surface.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in types)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(radius: 6, backgroundColor: pinColours[t]),
                    const SizedBox(width: 8),
                    Text(
                      addressTypeLabel(l10n, t),
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(mapAttribution, style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
