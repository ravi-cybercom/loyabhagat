import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/map/map_config.dart';
import '../../core/map/map_point.dart';

/// Tells the map where its centre is, and lets the screen move it.
class PickerMapController extends ChangeNotifier {
  PickerMapController(this.centre);

  /// The point under the pin; the map sets it as it moves.
  MapPoint centre;
  MapView? _moveTo;

  /// The last requested move; the map widget animates to it.
  MapView? get pendingMove => _moveTo;

  void moveTo(MapView view) {
    centre = view.centre;
    _moveTo = view;
    notifyListeners();
  }
}

/// Builds the map under the fixed pin. Tests swap it for a plain widget,
/// because the real map needs a device.
typedef PickerMapBuilder = Widget Function(
  MapView initial,
  PickerMapController controller,
  MapBase base,
);

final pickerMapBuilderProvider = Provider<PickerMapBuilder>(
  (ref) =>
      (initial, controller, base) => MapLibrePickerMap(
        initial: initial,
        controller: controller,
        base: base,
      ),
);

/// MapLibre with the street or satellite map. The user moves the map; the
/// point under the centre is the chosen one.
class MapLibrePickerMap extends StatefulWidget {
  const MapLibrePickerMap({
    required this.initial,
    required this.controller,
    required this.base,
    super.key,
  });

  final MapView initial;
  final PickerMapController controller;
  final MapBase base;

  @override
  State<MapLibrePickerMap> createState() => _MapLibrePickerMapState();
}

class _MapLibrePickerMapState extends State<MapLibrePickerMap> {
  MapLibreMapController? _map;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onMove);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onMove);
    super.dispose();
  }

  void _onMove() {
    final view = widget.controller.pendingMove;
    if (view == null) return;
    _map?.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(view.centre.latitude, view.centre.longitude),
        view.zoom,
      ),
    );
  }

  void _onIdle() {
    final target = _map?.cameraPosition?.target;
    if (target != null) {
      widget.controller.centre = MapPoint(target.latitude, target.longitude);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.initial.centre;
    return MapLibreMap(
      styleString: mapStyle(widget.base),
      initialCameraPosition: CameraPosition(
        target: LatLng(c.latitude, c.longitude),
        zoom: widget.initial.zoom,
      ),
      trackCameraPosition: true,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      compassEnabled: false,
      attributionButtonPosition: AttributionButtonPosition.bottomLeft,
      onMapCreated: (m) => _map = m,
      onCameraIdle: _onIdle,
      onMapClick: (_, latLng) => widget.controller.moveTo(
        MapView(
          MapPoint(latLng.latitude, latLng.longitude),
          _map?.cameraPosition?.zoom ?? widget.initial.zoom,
        ),
      ),
    );
  }
}
