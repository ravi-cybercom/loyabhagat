import 'dart:async';
import 'dart:math' show Point;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/address/address_models.dart';
import '../../core/map/map_config.dart';
import '../../core/map/map_models.dart';
import '../../core/map/map_point.dart';

/// Pin colours, one per address type (MAP-01). The legend uses the same.
/// One OKLCH lightness and chroma (0.58, 0.13), only the hue changes, so no
/// type looks heavier than another.
const pinColours = {
  AddressType.currentResidential: Color(0xFFBA5A42),
  AddressType.temporary: Color(0xFFA27000),
  AddressType.permanent: Color(0xFF347EC4),
  AddressType.business: Color(0xFF348F4F),
};

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// What the devotee map draws, and where the screen wants it to look.
class DevoteeMapController extends ChangeNotifier {
  MapPointsResult _data = MapPointsResult.empty;
  MapView? _moveTo;

  MapPointsResult get data => _data;
  MapView? get pendingMove => _moveTo;

  void show(MapPointsResult data) {
    _data = data;
    _moveTo = null;
    notifyListeners();
  }

  void moveTo(MapView view) {
    _moveTo = view;
    notifyListeners();
  }
}

/// Builds the map. Tests swap it for a plain widget, because MapLibre needs
/// a device.
typedef DevoteeMapBuilder = Widget Function({
  required MapView initial,
  required MapBase base,
  required DevoteeMapController controller,
  required void Function(MapBounds bounds) onIdle,
  required void Function(MapPin pin) onPinTap,
});

final devoteeMapBuilderProvider = Provider<DevoteeMapBuilder>(
  (ref) =>
      ({
        required initial,
        required base,
        required controller,
        required onIdle,
        required onPinTap,
      }) => MapLibreDevoteeMap(
        initial: initial,
        base: base,
        controller: controller,
        onIdle: onIdle,
        onPinTap: onPinTap,
      ),
);

const _pins = 'pins';
const _groups = 'groups';
const _pinDots = 'pin-dots';
const _pinClusters = 'pin-clusters';
const _pinClusterCount = 'pin-cluster-count';
const _groupDots = 'group-dots';
const _groupCount = 'group-count';

/// MapLibre with the street or satellite map. Pins are grouped on the phone
/// when they sit close together; when the database already grouped them, its
/// groups are drawn as they come.
class MapLibreDevoteeMap extends StatefulWidget {
  const MapLibreDevoteeMap({
    required this.initial,
    required this.base,
    required this.controller,
    required this.onIdle,
    required this.onPinTap,
    super.key,
  });

  final MapView initial;
  final MapBase base;
  final DevoteeMapController controller;
  final void Function(MapBounds bounds) onIdle;
  final void Function(MapPin pin) onPinTap;

  @override
  State<MapLibreDevoteeMap> createState() => _MapLibreDevoteeMapState();
}

class _MapLibreDevoteeMapState extends State<MapLibreDevoteeMap> {
  MapLibreMapController? _map;
  bool _ready = false;

  /// Counts style changes, so work begun on an old style can stop.
  int _style = 0;
  List<MapPin> _drawn = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChange);
  }

  /// A new style drops every source and layer, so nothing may be drawn until
  /// [_onStyleLoaded] has added them again.
  @override
  void didUpdateWidget(MapLibreDevoteeMap old) {
    super.didUpdateWidget(old);
    if (old.base != widget.base) {
      _ready = false;
      _style++;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChange);
    _map?.onFeatureTapped.remove(_onTap);
    super.dispose();
  }

  Map<String, dynamic> _collection(List<Map<String, dynamic>> features) => {
    'type': 'FeatureCollection',
    'features': features,
  };

  Map<String, dynamic> _feature(
    int id,
    MapPoint p,
    Map<String, Object?> props,
  ) => {
    'type': 'Feature',
    'id': id,
    'geometry': {
      'type': 'Point',
      'coordinates': [p.longitude, p.latitude],
    },
    'properties': props,
  };

  Future<void> _draw() async {
    final map = _map;
    if (map == null || !_ready) return;
    final data = widget.controller.data;
    _drawn = data.pins;
    await map.setGeoJsonSource(
      _pins,
      _collection([
        for (final (i, p) in data.pins.indexed)
          _feature(i, p.point, {
            'type': p.addressType.code,
            'deceased': p.deceased,
          }),
      ]),
    );
    await map.setGeoJsonSource(
      _groups,
      _collection([
        for (final (i, c) in data.clusters.indexed)
          _feature(i, c.point, {'count': c.count}),
      ]),
    );
  }

  void _onChange() {
    unawaited(_onThisStyle(_draw));
    final view = widget.controller.pendingMove;
    if (view != null) {
      unawaited(
        _map?.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(view.centre.latitude, view.centre.longitude),
            view.zoom,
          ),
        ),
      );
    }
  }

  Future<void> _onStyleLoaded() => _onThisStyle(_addLayers);

  /// Runs [work], ignoring its failure when the user has switched maps or
  /// left meanwhile: its sources and layers went with the old style.
  Future<void> _onThisStyle(Future<void> Function() work) async {
    final style = _style;
    try {
      await work();
    } on PlatformException {
      if (mounted && style == _style) rethrow;
    }
  }

  Future<void> _addLayers() async {
    final map = _map;
    if (map == null) return;
    final style = _style;
    final empty = _collection(const []);
    await map.addSource(
      _pins,
      GeojsonSourceProperties(
        data: empty,
        cluster: true,
        clusterRadius: 45,
        clusterMaxZoom: 15,
      ),
    );
    await map.addSource(_groups, GeojsonSourceProperties(data: empty));
    const clusterColour = '#6D1F1F';
    await map.addCircleLayer(
      _pins,
      _pinClusters,
      const CircleLayerProperties(
        circleColor: clusterColour,
        circleOpacity: 0.85,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
        circleRadius: [
          'step',
          ['get', 'point_count'],
          14,
          10,
          18,
          100,
          24,
        ],
      ),
      filter: ['has', 'point_count'],
    );
    await map.addSymbolLayer(
      _pins,
      _pinClusterCount,
      const SymbolLayerProperties(
        textField: ['get', 'point_count_abbreviated'],
        textFont: mapFont,
        textSize: 12,
        textColor: '#FFFFFF',
        textAllowOverlap: true,
      ),
      filter: ['has', 'point_count'],
      enableInteraction: false,
    );
    await map.addCircleLayer(
      _pins,
      _pinDots,
      CircleLayerProperties(
        circleColor: [
          'match',
          ['get', 'type'],
          for (final e in pinColours.entries) ...[e.key.code, _hex(e.value)],
          '#555555',
        ],
        circleRadius: 7,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
        circleOpacity: [
          'case',
          ['get', 'deceased'],
          0.45,
          1,
        ],
      ),
      filter: [
        '!',
        ['has', 'point_count'],
      ],
    );
    await map.addCircleLayer(
      _groups,
      _groupDots,
      const CircleLayerProperties(
        circleColor: clusterColour,
        circleOpacity: 0.7,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
        circleRadius: [
          'step',
          ['get', 'count'],
          14,
          50,
          18,
          500,
          24,
        ],
      ),
    );
    await map.addSymbolLayer(
      _groups,
      _groupCount,
      const SymbolLayerProperties(
        textField: [
          'to-string',
          ['get', 'count'],
        ],
        textFont: mapFont,
        textSize: 12,
        textColor: '#FFFFFF',
        textAllowOverlap: true,
      ),
      enableInteraction: false,
    );
    if (!mounted || style != _style) return;
    _ready = true;
    await _draw();
    await _onIdle();
  }

  void _onTap(
    Point<double> point,
    LatLng at,
    String id,
    String layerId,
    Annotation? annotation,
  ) {
    final map = _map;
    if (map == null) return;
    final zoom = map.cameraPosition?.zoom ?? widget.initial.zoom;
    switch (layerId) {
      case _pinDots:
        final i = int.tryParse(id);
        if (i != null && i >= 0 && i < _drawn.length) {
          widget.onPinTap(_drawn[i]);
        }
      case _pinClusters:
        final clusterId = int.tryParse(id);
        if (clusterId == null) return;
        unawaited(
          map
              .getClusterExpansionZoom(_pins, clusterId)
              .then(
                (z) =>
                    map.animateCamera(CameraUpdate.newLatLngZoom(at, z + 0.5)),
              ),
        );
      case _groupDots:
        unawaited(map.animateCamera(CameraUpdate.newLatLngZoom(at, zoom + 2)));
    }
  }

  Future<void> _onIdle() async {
    final map = _map;
    if (map == null || !_ready) return;
    final r = await map.getVisibleRegion();
    widget.onIdle(
      MapBounds(
        west: r.southwest.longitude,
        south: r.southwest.latitude,
        east: r.northeast.longitude,
        north: r.northeast.latitude,
      ),
    );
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
      myLocationEnabled: false,
      attributionButtonPosition: AttributionButtonPosition.bottomLeft,
      onMapCreated: (m) {
        _map = m;
        m.onFeatureTapped.add(_onTap);
      },
      onStyleLoadedCallback: () => unawaited(_onStyleLoaded()),
      onCameraIdle: () => unawaited(_onIdle()),
    );
  }
}
