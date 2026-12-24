import 'dart:convert';

/// The two maps the user can switch between.
enum MapBase { street, satellite }

/// The map style: OpenFreeMap's free vector tiles (OpenStreetMap data), no
/// key and no billing. Another style, for example self-hosted tiles, can be
/// set at build time with `--dart-define=MAP_STYLE_URL=...`.
const mapStyleUrl = String.fromEnvironment(
  'MAP_STYLE_URL',
  defaultValue: 'https://tiles.openfreemap.org/styles/liberty',
);

/// Satellite photos: EOxCloudless, made from the EU's Sentinel-2 images. No
/// key and no billing, free for non-commercial use with credit
/// (CC BY-NC-SA 4.0). One pixel is about 10 metres, so it shows villages,
/// roads and fields but not single houses. A sharper source can be set at
/// build time; set all three values together.
const satelliteTilesUrl = String.fromEnvironment(
  'SATELLITE_TILES_URL',
  defaultValue: 'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2025_3857/default/g/{z}/{y}/{x}.jpg',
);

/// The closest zoom the photos have detail for. The map enlarges them past
/// this instead of downloading more.
const satelliteMaxZoom = int.fromEnvironment(
  'SATELLITE_MAX_ZOOM',
  defaultValue: 14,
);

const satelliteCredits = String.fromEnvironment(
  'SATELLITE_CREDITS',
  defaultValue:
      'EOxCloudless (cloudless.eox.at) by EOX IT Services GmbH (Contains '
      'modified Copernicus Sentinel data 2025)',
);

/// Required by the OpenStreetMap, OpenMapTiles and OpenFreeMap licences.
const mapAttribution =
    '© OpenStreetMap contributors · OpenMapTiles · OpenFreeMap';

/// The credits to show on [base]. The satellite map's place names come from
/// OpenStreetMap too.
String mapCredits(MapBase base) => switch (base) {
  MapBase.street => mapAttribution,
  MapBase.satellite => '$satelliteCredits · $mapAttribution',
};

/// The font for text the app draws on the map. The map server has only the
/// Noto Sans family; without this MapLibre asks for one it does not have and
/// draws nothing.
const mapFont = ['Noto Sans Regular'];

/// What MapLibre loads for [base]: a style address, or a whole style as JSON.
String mapStyle(MapBase base) => switch (base) {
  MapBase.street => mapStyleUrl,
  MapBase.satellite => _satelliteStyle,
};

final _satelliteStyle = jsonEncode({
  'version': 8,
  'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  'sources': {
    'satellite': {
      'type': 'raster',
      'tiles': [satelliteTilesUrl],
      'tileSize': 256,
      'maxzoom': satelliteMaxZoom,
      'attribution': satelliteCredits,
    },
    'names': {'type': 'vector', 'url': 'https://tiles.openfreemap.org/planet'},
  },
  'layers': [
    {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': '#1B2A33'},
    },
    {'id': 'satellite', 'type': 'raster', 'source': 'satellite'},
    _names(
      'road-names',
      layer: 'transportation_name',
      minZoom: 13,
      classes: ['trunk', 'primary', 'secondary', 'tertiary', 'minor'],
      size: 12,
      alongLine: true,
    ),
    _names(
      'area-names',
      layer: 'place',
      minZoom: 11,
      classes: ['suburb', 'quarter', 'neighbourhood', 'hamlet'],
      size: 12,
    ),
    _names(
      'village-names',
      layer: 'place',
      minZoom: 9,
      classes: ['village'],
      size: 12,
    ),
    _names(
      'town-names',
      layer: 'place',
      minZoom: 6,
      classes: ['town'],
      size: 13,
    ),
    _names(
      'city-names',
      layer: 'place',
      minZoom: 3,
      classes: ['city'],
      size: 15,
    ),
  ],
});

/// White names with a dark edge, readable on any photo.
Map<String, Object> _names(
  String id, {
  required String layer,
  required int minZoom,
  required List<String> classes,
  required int size,
  bool alongLine = false,
}) => {
  'id': id,
  'type': 'symbol',
  'source': 'names',
  'source-layer': layer,
  'minzoom': minZoom,
  'filter': [
    'match',
    ['get', 'class'],
    classes,
    true,
    false,
  ],
  'layout': {
    'text-field': [
      'coalesce',
      ['get', 'name_en'],
      ['get', 'name'],
    ],
    'text-font': mapFont,
    'text-size': size,
    'text-max-width': 8,
    if (alongLine) 'symbol-placement': 'line',
  },
  'paint': {
    'text-color': '#FFFFFF',
    'text-halo-color': '#000000',
    'text-halo-width': 1.2,
  },
};
