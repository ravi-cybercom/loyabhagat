import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/map/map_config.dart';

void main() {
  test('the street map keeps its style address', () {
    expect(mapStyle(MapBase.street), mapStyleUrl);
  });

  test('the satellite style draws photos first and names on top', () {
    final style = jsonDecode(mapStyle(MapBase.satellite)) as Map;
    expect(style['version'], 8);
    // Without glyphs neither place names nor group counts can be drawn.
    expect(style['glyphs'], contains('{fontstack}'));

    final sources = style['sources'] as Map;
    final photos = sources['satellite'] as Map;
    expect(photos['type'], 'raster');
    expect((photos['tiles'] as List).single, contains('{z}/{y}/{x}'));

    final layers = (style['layers'] as List).cast<Map<String, dynamic>>();
    final raster = layers.indexWhere((l) => l['type'] == 'raster');
    final names = layers.indexWhere((l) => l['type'] == 'symbol');
    expect(raster, isNonNegative);
    expect(names, greaterThan(raster));
    for (final l in layers) {
      if (l['source'] != null) expect(sources, contains(l['source']));
    }
  });

  test('with an Esri key the photos are sharp enough to find a house', () {
    final photos = satellitePhotos('abc+/=');
    expect(
      photos.tiles,
      'https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/'
      'MapServer/tile/{z}/{y}/{x}?token=abc%2B%2F%3D',
    );
    expect(photos.showsHouses, isTrue);
    expect(photos.credits, contains('Powered by Esri'));
  });

  test('without a key the photos need no account but are coarse', () {
    for (final key in ['', '  ']) {
      final photos = satellitePhotos(key);
      expect(photos.tiles, contains('tiles.maps.eox.at'));
      expect(photos.showsHouses, isFalse);
      expect(photos.credits, contains('Copernicus'));
    }
  });

  test('each map names the people it must credit', () {
    expect(mapCredits(MapBase.street), contains('OpenStreetMap'));
    expect(mapCredits(MapBase.satellite), contains('OpenStreetMap'));
    expect(
      mapCredits(MapBase.satellite),
      contains('Contains modified Copernicus Sentinel data'),
    );
  });
}
