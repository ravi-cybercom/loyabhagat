/// Devotee addresses as returned by the M5 database functions
/// (supabase/migrations/20261217140000_m5_addresses.sql).
library;

import '../map/map_point.dart';

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

String? _iso(DateTime? d) => d?.toIso8601String().substring(0, 10);

enum AddressType {
  currentResidential('current_residential'),
  permanent('permanent'),
  temporary('temporary'),
  business('business');

  const AddressType(this.code);

  final String code;

  static AddressType fromCode(String c) =>
      values.firstWhere((t) => t.code == c, orElse: () => temporary);

  /// Only one current address of this type at a time (BR-11).
  bool get isSingle => this == currentResidential || this == permanent;

  bool get needsOwnership => isSingle;

  bool get hasOwnership => this != business;

  /// Where "living away" details (reason, expected return) apply.
  bool get hasStayDetails => this == currentResidential || this == temporary;

  /// Temporary and business addresses can be ended; the others are changed.
  bool get canEnd => !isSingle;
}

enum HouseOwnership {
  owned('owned'),
  rented('rented'),
  familyOwned('family_owned'),
  other('other'),
  unknown('unknown');

  const HouseOwnership(this.code);

  final String code;

  static HouseOwnership? fromCode(String? c) =>
      values.where((t) => t.code == c).firstOrNull;
}

enum StayReason {
  employment,
  education,
  business,
  marriage,
  medical,
  other;

  static StayReason? fromCode(String? c) =>
      values.where((t) => t.name == c).firstOrNull;
}

enum VerificationStatus {
  unverified('unverified'),
  verified('verified'),
  needsCorrection('needs_correction');

  const VerificationStatus(this.code);

  final String code;

  static VerificationStatus fromCode(String? c) =>
      values.firstWhere((t) => t.code == c, orElse: () => unverified);
}

class Address {
  const Address({
    required this.id,
    required this.type,
    required this.geoUnitId,
    required this.place,
    required this.validFrom,
    this.placeGu,
    this.ownership,
    this.landmark,
    this.fullAddress,
    this.postalCode,
    this.hasLocation = false,
    this.point,
    this.verification = VerificationStatus.unverified,
    this.validTo,
    this.changeReason,
    this.stayReason,
    this.employmentLocation,
    this.expectedReturn,
    this.actualReturn,
  });

  factory Address.fromJson(Map<String, dynamic> j) {
    final lat = (j['latitude'] as num?)?.toDouble();
    final lng = (j['longitude'] as num?)?.toDouble();
    return Address(
      id: j['id'] as String,
      type: AddressType.fromCode(j['address_type'] as String),
      ownership: HouseOwnership.fromCode(j['house_ownership'] as String?),
      geoUnitId: j['geo_unit_id'] as String,
      place: j['place'] as String? ?? '',
      placeGu: j['place_gu'] as String?,
      landmark: j['landmark'] as String?,
      fullAddress: j['full_address'] as String?,
      postalCode: j['postal_code'] as String?,
      hasLocation: j['has_location'] as bool? ?? false,
      point: lat == null || lng == null
          ? null
          : MapPoint(lat, lng, j['location_source'] as String? ?? 'map_pin'),
      verification: VerificationStatus.fromCode(
        j['verification_status'] as String?,
      ),
      validFrom: DateTime.parse(j['valid_from'] as String).toLocal(),
      validTo: _date(j['valid_to']),
      changeReason: j['change_reason'] as String?,
      stayReason: StayReason.fromCode(j['stay_reason'] as String?),
      employmentLocation: j['employment_location'] as String?,
      expectedReturn: _date(j['expected_return_date']),
      actualReturn: _date(j['actual_return_date']),
    );
  }

  final String id;
  final AddressType type;
  final HouseOwnership? ownership;
  final String geoUnitId;
  final String place;
  final String? placeGu;
  final String? landmark;
  final String? fullAddress;
  final String? postalCode;

  /// True when a map point is saved, even if this user may not see it.
  final bool hasLocation;

  /// Only for users allowed to see coordinates.
  final MapPoint? point;
  final VerificationStatus verification;
  final DateTime validFrom;
  final DateTime? validTo;
  final String? changeReason;
  final StayReason? stayReason;
  final String? employmentLocation;
  final DateTime? expectedReturn;
  final DateTime? actualReturn;

  bool get isCurrent => validTo == null;
}

class AddressBook {
  const AddressBook({
    required this.addresses,
    this.outsideHomeCity,
    this.outsideBranchArea,
    this.canEdit = false,
    this.canViewCoordinates = false,
  });

  factory AddressBook.fromJson(Map<String, dynamic> j) => AddressBook(
    addresses: [
      for (final a in j['addresses'] as List<dynamic>? ?? const [])
        Address.fromJson(Map<String, dynamic>.from(a as Map)),
    ],
    outsideHomeCity: j['outside_home_city'] as bool?,
    outsideBranchArea: j['outside_branch_area'] as bool?,
    canEdit: j['can_edit'] as bool? ?? false,
    canViewCoordinates: j['can_view_coordinates'] as bool? ?? false,
  );

  final List<Address> addresses;

  /// Null when it cannot be worked out (no permanent address, say).
  final bool? outsideHomeCity;
  final bool? outsideBranchArea;
  final bool canEdit;
  final bool canViewCoordinates;

  Iterable<Address> get current => addresses.where((a) => a.isCurrent);

  Address? byId(String id) => addresses.where((a) => a.id == id).firstOrNull;

  /// Types that can be added now (a second home or permanent address has to
  /// be a change instead).
  List<AddressType> get addableTypes => [
    for (final t in AddressType.values)
      if (!t.isSingle || !current.any((a) => a.type == t)) t,
  ];
}

/// The editable fields, as sent to the add, change and correct functions.
class AddressDraft {
  const AddressDraft({
    required this.type,
    this.geoUnitId,
    this.ownership,
    this.landmark,
    this.fullAddress,
    this.postalCode,
    this.point,
    this.sendPoint = true,
    this.stayReason,
    this.employmentLocation,
    this.expectedReturn,
    this.validFrom,
  });

  /// The address as it stands, to correct it. [point] replaces the saved
  /// point only when [sendPoint] is true.
  factory AddressDraft.fromAddress(
    Address a, {
    MapPoint? point,
    bool sendPoint = false,
  }) => AddressDraft(
    type: a.type,
    geoUnitId: a.geoUnitId,
    ownership: a.ownership,
    landmark: a.landmark,
    fullAddress: a.fullAddress,
    postalCode: a.postalCode,
    point: point,
    sendPoint: sendPoint,
    stayReason: a.stayReason,
    employmentLocation: a.employmentLocation,
    expectedReturn: a.expectedReturn,
  );

  final AddressType type;
  final String? geoUnitId;
  final HouseOwnership? ownership;
  final String? landmark;
  final String? fullAddress;
  final String? postalCode;
  final MapPoint? point;

  /// False leaves the saved point as it is. Editors never see saved points,
  /// so a correction must not send an empty one by accident.
  final bool sendPoint;
  final StayReason? stayReason;
  final String? employmentLocation;
  final DateTime? expectedReturn;
  final DateTime? validFrom;

  Map<String, dynamic> toJson() => {
    'address_type': type.code,
    'geo_unit_id': geoUnitId,
    if (type.hasOwnership) 'house_ownership': ownership?.code,
    'landmark': landmark,
    'full_address': fullAddress,
    'postal_code': postalCode,
    if (sendPoint) ...{
      'latitude': point?.latitude,
      'longitude': point?.longitude,
      'location_source': point?.source,
    },
    if (type.hasStayDetails) ...{
      'stay_reason': stayReason?.name,
      'employment_location': employmentLocation,
      'expected_return_date': _iso(expectedReturn),
    },
    'valid_from': ?_iso(validFrom),
  };
}

/// Indian PIN codes have six digits; elsewhere 3 to 12 letters and digits.
bool isValidPostalCode(String v) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9 -]{1,10}[A-Za-z0-9]$').hasMatch(v.trim());
