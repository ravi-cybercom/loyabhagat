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

/// Where satellite photos come from.
class SatellitePhotos {
  const SatellitePhotos({
    required this.tiles,
    required this.maxZoom,
    required this.credits,
  });

  final String tiles;

  /// The closest zoom the photos have detail for. The map enlarges them past
  /// this instead of downloading more.
  final int maxZoom;
  final String credits;

  /// Whether a single house can be made out.
  bool get showsHouses => maxZoom >= 17;
}

/// Esri World Imagery when there is a key, which shows single houses.
/// Without one, EOxCloudless: photos from the EU's Sentinel-2, free without
/// an account for non-commercial use with credit (CC BY-NC-SA 4.0), but at
/// about 10 metres a pixel they show villages and roads, not houses.
SatellitePhotos satellitePhotos(String esriKey) {
  final key = esriKey.trim();
  if (key.isEmpty) {
    return const SatellitePhotos(
      tiles: 'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2025_3857/default/g/{z}/{y}/{x}.jpg',
      maxZoom: 14,
      credits:
          'EOxCloudless (cloudless.eox.at) by EOX IT Services GmbH (Contains '
          'modified Copernicus Sentinel data 2025)',
    );
  }
  return SatellitePhotos(
    tiles:
        'https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/'
        'MapServer/tile/{z}/{y}/{x}?token=${Uri.encodeQueryComponent(key)}',
    // Esri has closer photos of some cities only.
    maxZoom: 18,
    credits:
        'Powered by Esri · Esri, Vantor, Earthstar Geographics, and the GIS '
        'User Community',
  );
}

/// The photos this build uses. The key comes from the free ArcGIS Location
/// Platform account (docs/06-deployment-runbook.md) and lasts at most a year.
final satellite = satellitePhotos(const String.fromEnvironment('ESRI_API_KEY'));

/// Required by the OpenStreetMap, OpenMapTiles and OpenFreeMap licences.
const mapAttribution =
    '© OpenStreetMap contributors · OpenMapTiles · OpenFreeMap';

/// The credits to show on [base]. The satellite map's place names come from
/// OpenStreetMap too.
String mapCredits(MapBase base) => switch (base) {
  MapBase.street => mapAttribution,
  MapBase.satellite => '${satellite.credits} · $mapAttribution',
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
      'tiles': [satellite.tiles],
      'tileSize': 256,
      'maxzoom': satellite.maxZoom,
      'attribution': satellite.credits,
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
