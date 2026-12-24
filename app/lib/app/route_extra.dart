import 'dart:convert';

import '../core/devotee/devotee_search.dart';
import '../features/dashboard/dashboard_charts.dart';

/// Saves what a route was opened with in the browser's history, so Back and
/// refresh on the website show the same filtered list again.
class RouteExtraCodec extends Codec<Object?, Object?> {
  const RouteExtraCodec();

  @override
  Converter<Object?, Object?> get encoder => const _Encoder();

  @override
  Converter<Object?, Object?> get decoder => const _Decoder();
}

Map<String, Object?> _filters(DevoteeFilters f) => {
  'filters': f.toJson(),
  // Names are shown on the filter chips but are not part of toJson.
  'place': ?f.placeName,
  'family': ?f.familyName,
};

DevoteeFilters _toFilters(Map<Object?, Object?> j) =>
    DevoteeFilters.fromJson(Map<String, dynamic>.from(j['filters']! as Map))
        .copyWith(placeName: j['place'], familyName: j['family']);

class _Encoder extends Converter<Object?, Object?> {
  const _Encoder();

  @override
  Object? convert(Object? input) => switch (input) {
    DashboardDrill(:final filters, :final title) => {
      'type': 'drill',
      'title': title,
      ..._filters(filters),
    },
    final DevoteeFilters f => {'type': 'filters', ..._filters(f)},
    _ => null,
  };
}

class _Decoder extends Converter<Object?, Object?> {
  const _Decoder();

  @override
  Object? convert(Object? input) => switch (input) {
    {'type': 'drill', 'title': final String title} => DashboardDrill(
      _toFilters(input),
      title,
    ),
    {'type': 'filters'} => _toFilters(input),
    _ => null,
  };
}
