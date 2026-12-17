import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../errors/app_exception.dart';
import 'map_point.dart';

/// The phone's current position, for the "Use my location" button.
abstract interface class LocationService {
  /// Asks for permission if needed. Throws [AppException] with code
  /// 'location_off' or 'location_denied' when it cannot.
  Future<MapPoint> currentPosition();
}

class GeolocatorLocationService implements LocationService {
  @override
  Future<MapPoint> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const AppException('Location is turned off', code: 'location_off');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const AppException(
        'Location permission was not given',
        code: 'location_denied',
      );
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return MapPoint(p.latitude, p.longitude, 'gps');
  }
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => GeolocatorLocationService(),
);
