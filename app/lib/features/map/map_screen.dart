import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/devotee/devotee_search.dart';
import '../../core/map/map_models.dart';
import '../../core/map/map_point.dart';
import '../../core/map/map_providers.dart';
import '../../core/settings/settings_models.dart';
import '../../core/settings/settings_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../addresses/address_labels.dart';
import '../devotees/devotee_filter_screen.dart';
import 'devotee_map.dart';
import 'map_base_switch.dart';
import 'map_card_sheet.dart';
import '../../shared/layout.dart';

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

/// The address types drawn when the user has not chosen any.
const _usualTypes = {'current_residential', 'temporary'};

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

  /// "Hide all pins": the map stays empty and asks for nothing.
  bool _hidden = false;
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
    if (_hidden) return;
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
    await _show(f);
  }

  Future<void> _show(DevoteeFilters filters) async {
    setState(() {
      _filters = filters;
      _hidden = false;
    });
    await _load();
  }

  void _hide() {
    _wait?.cancel();
    // Answers still on their way are no longer wanted.
    _request++;
    _map.show(MapPointsResult.empty);
    setState(() {
      _hidden = true;
      _loading = false;
      _error = null;
      _data = null;
    });
  }

  /// The address types being drawn.
  Set<String> get _shown => _hidden
      ? const {}
      : _filters.addressTypes.isEmpty
      ? _usualTypes
      : _filters.addressTypes;

  void _toggleType(String code, bool on) {
    final next = on ? {..._shown, code} : ({..._shown}..remove(code));
    if (next.isEmpty) return _hide();
    // The usual types are the same as no choice, so they are not counted as
    // a filter.
    final usual = setEquals(next, _usualTypes);
    unawaited(_show(_filters.copyWith(addressTypes: usual ? {} : next)));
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
    final base = ref.watch(mapBaseProvider);
    return PageScaffold(
      title: l10n.navMap,
      flush: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: _startView == null
                ? const Center(child: CircularProgressIndicator())
                : build(
                    initial: _startView!,
                    base: base,
                    controller: _map,
                    onIdle: _onIdle,
                    onPinTap: (pin) => showMapCard(context, pin.addressId),
                  ),
          ),
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Column(
              children: [
                _controls(l10n),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: _status(context, l10n),
                ),
              ],
            ),
          ),
          Positioned(
            left: 48,
            right: 12,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Above the switch, so longer credits do not move it.
                MapCredits(base: base),
                const SizedBox(height: 8),
                const MapBaseSwitch(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The filters, always in sight on the map: all filters, hide or show every
  /// pin, and a chip per address type in its pin colour.
  Widget _controls(AppLocalizations l10n) {
    final count = mapFilterCount(_filters);
    final scheme = Theme.of(context).colorScheme;
    Widget row(List<Widget> children) => SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(spacing: 8, children: children),
      ),
    );
    return Column(
      children: [
        row([
          ActionChip(
            key: const Key('map-filters'),
            elevation: 2,
            backgroundColor: scheme.surface,
            avatar: const Icon(Icons.filter_list),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Text(l10n.mapFilters),
                if (count > 0) Badge(label: Text('$count')),
              ],
            ),
            onPressed: _editFilters,
          ),
          ActionChip(
            key: const Key('map-hide'),
            elevation: 2,
            backgroundColor: scheme.surface,
            avatar: Icon(
              _hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            label: Text(_hidden ? l10n.mapShowPins : l10n.mapHidePins),
            onPressed: _hidden ? () => _show(_filters) : _hide,
          ),
          if (count > 0)
            ActionChip(
              key: const Key('map-clear'),
              elevation: 2,
              backgroundColor: scheme.surface,
              avatar: const Icon(Icons.close),
              label: Text(l10n.mapClearFilters),
              onPressed: () => _show(const DevoteeFilters()),
            ),
        ]),
        row([
          // The usual types first, so what is drawn shows without scrolling.
          for (final t in [
            ...AddressType.values.where((t) => _usualTypes.contains(t.code)),
            ...AddressType.values.where((t) => !_usualTypes.contains(t.code)),
          ])
            FilterChip(
              key: Key('map-type-${t.code}'),
              elevation: 2,
              backgroundColor: scheme.surface,
              // The dot keeps the pin colour; the tick says it is on.
              avatar: CircleAvatar(
                backgroundColor: pinColours[t],
                child: _shown.contains(t.code)
                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : null,
              ),
              showCheckmark: false,
              label: Text(addressTypeLabel(l10n, t)),
              selected: _shown.contains(t.code),
              onSelected: (on) => _toggleType(t.code, on),
            ),
        ]),
      ],
    );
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
    if (_hidden) {
      return pill(key: const Key('map-status'), Text(l10n.mapHidden));
    }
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
