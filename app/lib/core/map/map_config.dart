/// The map style: OpenFreeMap's free vector tiles (OpenStreetMap data), no
/// key and no billing. Another style, for example self-hosted tiles, can be
/// set at build time with `--dart-define=MAP_STYLE_URL=...`.
const mapStyleUrl = String.fromEnvironment(
  'MAP_STYLE_URL',
  defaultValue: 'https://tiles.openfreemap.org/styles/liberty',
);

/// Required by the OpenStreetMap, OpenMapTiles and OpenFreeMap licences.
const mapAttribution =
    '© OpenStreetMap contributors · OpenMapTiles · OpenFreeMap';
