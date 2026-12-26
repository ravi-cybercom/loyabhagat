import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/map/location_service.dart';
import '../../core/map/map_config.dart';
import '../../core/map/map_point.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import 'map_base_switch.dart';
import 'picker_map.dart';

/// ADDR-03: move the map until the pin sits on the house, or use the phone's
/// location, then save. Pops with the [MapPoint], or null if cancelled.
class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({this.initial, this.geoUnitId, super.key});

  /// The saved point, when the user may see it.
  final MapPoint? initial;

  /// The address's place, to open the map near it when there is no point.
  final String? geoUnitId;

  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  MapView? _start;
  PickerMapController? _controller;
  bool _locating = false;

  /// The phone's position, if "Use my location" was pressed.
  MapPoint? _gpsPoint;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    var view = MapView.india;
    if (widget.initial != null) {
      view = MapView(widget.initial!, 17);
    } else if (widget.geoUnitId != null) {
      try {
        view =
            await ref
                .read(addressRepositoryProvider)
                .centreFor(widget.geoUnitId!) ??
            view;
      } catch (_) {
        // The map still opens on India.
      }
    }
    if (!mounted) return;
    setState(() {
      _start = view;
      _controller = PickerMapController(view.centre);
    });
  }

  Future<void> _useMyLocation() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _locating = true);
    try {
      final p = await ref.read(locationServiceProvider).currentPosition();
      _controller!.moveTo(MapView(p, 18));
      _gpsPoint = p;
    } on AppException catch (e) {
      if (mounted) {
        showMessage(
          context,
          e.code == 'location_off'
              ? l10n.mapLocationOff
              : l10n.mapLocationDenied,
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _save() {
    final c = _controller!.centre;
    final gps = _gpsPoint;
    // Still on the phone's position (within about a metre): it came from GPS.
    final fromGps =
        gps != null &&
        (gps.latitude - c.latitude).abs() < 0.00001 &&
        (gps.longitude - c.longitude).abs() < 0.00001;
    Navigator.pop(
      context,
      MapPoint(c.latitude, c.longitude, fromGps ? 'gps' : 'map_pin'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final start = _start;
    final controller = _controller;
    final buildMap = ref.watch(pickerMapBuilderProvider);
    final canUseSatellite = ref.watch(satelliteShowsHousesProvider);
    final base = canUseSatellite ? ref.watch(mapBaseProvider) : MapBase.street;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.mapPickTitle),
        actions: [
          TextButton(
            key: const Key('map-save'),
            onPressed: controller == null ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
      body: start == null || controller == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Positioned.fill(child: buildMap(start, controller, base)),
                Positioned(
                  left: 16,
                  right: 16,
                  top: 12,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(l10n.mapPickHelp),
                    ),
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
                      MapCredits(base: base),
                      const SizedBox(height: 8),
                      if (canUseSatellite) ...[
                        const MapBaseSwitch(),
                        const SizedBox(height: 12),
                      ],
                      FloatingActionButton.extended(
                        key: const Key('map-my-location'),
                        heroTag: null,
                        onPressed: _locating ? null : _useMyLocation,
                        icon: _locating
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.my_location),
                        label: Text(l10n.mapUseMyLocation),
                      ),
                    ],
                  ),
                ),
                // The pin's tip marks the centre of the map. Drawn last, so
                // nothing covers it on a small phone.
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 48),
                      child: Icon(
                        Icons.location_on,
                        size: 48,
                        // Stands out on both maps, light or dark theme.
                        color: Color(0xFFB3261E),
                        shadows: [Shadow(color: Colors.white, blurRadius: 6)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
