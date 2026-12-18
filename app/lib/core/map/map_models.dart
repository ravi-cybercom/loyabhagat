import '../address/address_models.dart';
import '../lifecycle/lifecycle_models.dart';
import 'map_point.dart';

/// The part of the map on screen, in degrees.
class MapBounds {
  const MapBounds({
    required this.west,
    required this.south,
    required this.east,
    required this.north,
  });

  final double west;
  final double south;
  final double east;
  final double north;

  @override
  bool operator ==(Object other) =>
      other is MapBounds &&
      other.west == west &&
      other.south == south &&
      other.east == east &&
      other.north == north;

  @override
  int get hashCode => Object.hash(west, south, east, north);
}

double _d(Object? v) => (v as num).toDouble();

/// One address on the map (BR-42: only for users who may see coordinates).
class MapPin {
  const MapPin({
    required this.addressId,
    required this.devoteeId,
    required this.addressType,
    required this.deceased,
    required this.point,
  });

  factory MapPin.fromJson(Map<String, dynamic> j) => MapPin(
    addressId: j['address_id'] as String,
    devoteeId: j['devotee_id'] as String,
    addressType: AddressType.fromCode(j['address_type'] as String),
    deceased: j['deceased'] as bool? ?? false,
    point: MapPoint(_d(j['latitude']), _d(j['longitude'])),
  );

  final String addressId;
  final String devoteeId;
  final AddressType addressType;
  final bool deceased;
  final MapPoint point;
}

/// A group of pins the database counted together because the area on screen
/// holds too many to draw one by one.
class MapCluster {
  const MapCluster({required this.count, required this.point});

  factory MapCluster.fromJson(Map<String, dynamic> j) => MapCluster(
    count: (j['count'] as num).toInt(),
    point: MapPoint(_d(j['latitude']), _d(j['longitude'])),
  );

  final int count;
  final MapPoint point;
}

/// What the map shows for one area and one set of filters.
class MapPointsResult {
  const MapPointsResult({
    required this.total,
    this.pins = const [],
    this.clusters = const [],
  });

  factory MapPointsResult.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> rows(String key) => [
      for (final r in j[key] as List? ?? const []) r as Map<String, dynamic>,
    ];
    return MapPointsResult(
      total: (j['total'] as num?)?.toInt() ?? 0,
      pins: [for (final r in rows('points')) MapPin.fromJson(r)],
      clusters: [for (final r in rows('clusters')) MapCluster.fromJson(r)],
    );
  }

  static const empty = MapPointsResult(total: 0);

  final int total;
  final List<MapPin> pins;
  final List<MapCluster> clusters;

  /// True when there were too many pins to send one by one.
  bool get grouped => clusters.isNotEmpty && pins.isEmpty;
}

/// The marker summary card (MAP-03). Fields the user may not see come back
/// empty from the database.
class MapCard {
  const MapCard({
    required this.addressId,
    required this.devoteeId,
    required this.devoteeCode,
    required this.fullName,
    required this.addressType,
    required this.point,
    this.fullNameGu,
    this.gender,
    this.age,
    this.deceased = false,
    this.archived = false,
    this.branchName,
    this.branchNameGu,
    this.categoryName,
    this.categoryNameGu,
    this.association,
    this.mobile,
    this.whatsapp,
    this.canViewPhoto = false,
    this.place,
    this.placeGu,
    this.fullAddress,
    this.landmark,
    this.postalCode,
    this.stayReason,
    this.expectedReturn,
  });

  factory MapCard.fromJson(Map<String, dynamic> j) {
    final a = j['address'] as Map<String, dynamic>? ?? const {};
    final c = j['category'] as Map<String, dynamic>?;
    final assoc = j['association_status'] as String?;
    final back = a['expected_return_date'] as String?;
    return MapCard(
      addressId: j['address_id'] as String,
      devoteeId: j['devotee_id'] as String,
      devoteeCode: j['devotee_code'] as String? ?? '',
      fullName: j['full_name'] as String? ?? '',
      fullNameGu: _blank(j['full_name_gu']),
      gender: j['gender'] as String?,
      age: (j['age'] as num?)?.toInt(),
      deceased: j['life_status'] == 'deceased',
      archived: j['record_status'] == 'archived',
      branchName: j['branch_name'] as String?,
      branchNameGu: _blank(j['branch_name_gu']),
      categoryName: c?['name'] as String?,
      categoryNameGu: _blank(c?['name_gu']),
      association: assoc == null ? null : AssociationStatus.fromCode(assoc),
      mobile: _blank(j['mobile']),
      whatsapp: _blank(j['whatsapp']),
      canViewPhoto: j['can_view_photo'] as bool? ?? false,
      addressType: AddressType.fromCode(
        a['address_type'] as String? ?? 'temporary',
      ),
      place: _blank(a['place']),
      placeGu: _blank(a['place_gu']),
      fullAddress: _blank(a['full_address']),
      landmark: _blank(a['landmark']),
      postalCode: _blank(a['postal_code']),
      stayReason: _blank(a['stay_reason']),
      expectedReturn: back == null ? null : DateTime.tryParse(back),
      point: MapPoint(_d(a['latitude']), _d(a['longitude'])),
    );
  }

  final String addressId;
  final String devoteeId;
  final String devoteeCode;
  final String fullName;
  final String? fullNameGu;
  final String? gender;
  final int? age;
  final bool deceased;
  final bool archived;
  final String? branchName;
  final String? branchNameGu;
  final String? categoryName;
  final String? categoryNameGu;
  final AssociationStatus? association;
  final String? mobile;
  final String? whatsapp;
  final bool canViewPhoto;
  final AddressType addressType;
  final String? place;
  final String? placeGu;
  final String? fullAddress;
  final String? landmark;
  final String? postalCode;
  final String? stayReason;
  final DateTime? expectedReturn;
  final MapPoint point;

  /// A `geo:` link, so "Navigate" opens whichever map app the phone has
  /// (planning report: no paid API).
  Uri get geoUri {
    final ll =
        '${point.latitude.toStringAsFixed(6)},'
        '${point.longitude.toStringAsFixed(6)}';
    return Uri.parse('geo:$ll?q=$ll');
  }
}

String? _blank(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}
