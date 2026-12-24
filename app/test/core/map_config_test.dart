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

  test('each map names the people it must credit', () {
    expect(mapCredits(MapBase.street), contains('OpenStreetMap'));
    expect(mapCredits(MapBase.satellite), contains('OpenStreetMap'));
    expect(
      mapCredits(MapBase.satellite),
      contains('Contains modified Copernicus Sentinel data'),
    );
  });
}
