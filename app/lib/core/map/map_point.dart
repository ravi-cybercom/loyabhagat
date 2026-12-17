/// A point on the map and how it was obtained
/// ('map_pin', 'gps', 'geocoded' or 'imported').
class MapPoint {
  const MapPoint(this.latitude, this.longitude, [this.source = 'map_pin']);

  final double latitude;
  final double longitude;
  final String source;

  /// A link that opens the point on openstreetmap.org.
  Uri get osmUri => Uri.https('www.openstreetmap.org', '/', {
    'mlat': latitude.toStringAsFixed(6),
    'mlon': longitude.toStringAsFixed(6),
  }).replace(fragment: 'map=17/$latitude/$longitude');

  @override
  bool operator ==(Object other) =>
      other is MapPoint &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.source == source;

  @override
  int get hashCode => Object.hash(latitude, longitude, source);
}

/// Where the map opens: a point and a zoom level.
class MapView {
  const MapView(this.centre, this.zoom);

  final MapPoint centre;
  final double zoom;

  /// The whole of India, used when nothing better is known.
  static const india = MapView(MapPoint(22.5937, 78.9629), 4);
}
