/// Geography and branch data as returned by the M3 database functions
/// (supabase/migrations/20261217120000_m3_geography_branches.sql).
library;

/// Levels of the geography tree, top first. Mirrors `core.geo_level`.
enum GeoLevel {
  country,
  state,
  district,
  city,
  area;

  static GeoLevel fromCode(String code) =>
      values.firstWhere((l) => l.name == code, orElse: () => area);

  /// Levels a new place under a [parent] of this level may have. Levels can
  /// be skipped (for example a city straight under a country abroad).
  List<GeoLevel> get childLevels => values.sublist(index + 1);
}

/// Picks the Gujarati name when the app is in Gujarati and one is set.
String localName(String name, String? nameGu, String languageCode) =>
    languageCode == 'gu' && nameGu != null && nameGu.isNotEmpty ? nameGu : name;

class GeoUnit {
  const GeoUnit({
    required this.id,
    required this.parentId,
    required this.level,
    required this.name,
    this.nameGu,
    this.postalCodes = const [],
    this.isActive = true,
    this.childCount = 0,
  });

  factory GeoUnit.fromJson(Map<String, dynamic> json) => GeoUnit(
    id: json['id'] as String,
    parentId: json['parent_id'] as String?,
    level: GeoLevel.fromCode(json['level'] as String),
    name: json['name'] as String,
    nameGu: json['name_gu'] as String?,
    postalCodes: [
      for (final c in json['postal_codes'] as List<dynamic>? ?? const [])
        c as String,
    ],
    isActive: json['is_active'] as bool? ?? true,
    childCount: (json['child_count'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String? parentId;
  final GeoLevel level;
  final String name;
  final String? nameGu;
  final List<String> postalCodes;
  final bool isActive;
  final int childCount;
}

/// One step of a breadcrumb (a place and its ancestors, top first).
class GeoCrumb {
  const GeoCrumb({
    required this.id,
    required this.level,
    required this.name,
    this.nameGu,
  });

  factory GeoCrumb.fromJson(Map<String, dynamic> json) => GeoCrumb(
    id: json['id'] as String,
    level: GeoLevel.fromCode(json['level'] as String),
    name: json['name'] as String,
    nameGu: json['name_gu'] as String?,
  );

  final String id;
  final GeoLevel level;
  final String name;
  final String? nameGu;
}

/// A search hit with its full name ("Maninagar, Ahmedabad, Gujarat, India").
class GeoHit {
  const GeoHit({
    required this.id,
    required this.level,
    required this.name,
    required this.fullName,
    this.fullNameGu,
  });

  factory GeoHit.fromJson(Map<String, dynamic> json) => GeoHit(
    id: json['id'] as String,
    level: GeoLevel.fromCode(json['level'] as String),
    name: json['name'] as String,
    fullName: json['full_name'] as String,
    fullNameGu: json['full_name_gu'] as String?,
  );

  final String id;
  final GeoLevel level;
  final String name;
  final String fullName;
  final String? fullNameGu;
}

class BranchCoverage {
  const BranchCoverage({
    required this.coverageId,
    required this.geoUnitId,
    required this.fullName,
    required this.validFrom,
    this.fullNameGu,
    this.validTo,
  });

  factory BranchCoverage.fromJson(Map<String, dynamic> json) => BranchCoverage(
    coverageId: json['coverage_id'] as String,
    geoUnitId: json['geo_unit_id'] as String,
    fullName: json['full_name'] as String? ?? '',
    fullNameGu: json['full_name_gu'] as String?,
    validFrom: DateTime.parse(json['valid_from'] as String).toLocal(),
    validTo: json['valid_to'] == null
        ? null
        : DateTime.parse(json['valid_to'] as String).toLocal(),
  );

  final String coverageId;
  final String geoUnitId;
  final String fullName;
  final String? fullNameGu;
  final DateTime validFrom;

  /// Null while the branch still covers the place.
  final DateTime? validTo;

  bool get isOpen => validTo == null;
}

class Branch {
  const Branch({
    required this.id,
    required this.code,
    required this.name,
    this.nameGu,
    this.isActive = true,
    this.coverage = const [],
  });

  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    nameGu: json['name_gu'] as String?,
    isActive: json['is_active'] as bool? ?? true,
    coverage: [
      for (final c in json['coverage'] as List<dynamic>? ?? const [])
        BranchCoverage.fromJson(Map<String, dynamic>.from(c as Map)),
    ],
  );

  final String id;
  final String code;
  final String name;
  final String? nameGu;
  final bool isActive;

  /// Places the branch covers today.
  final List<BranchCoverage> coverage;
}

enum ScopeKind { geo, branch }

/// One of a staff member's areas: a place (and everything inside it) or a
/// branch (and every place it covers).
class UserScope {
  const UserScope({
    required this.kind,
    required this.id,
    required this.name,
    required this.fullName,
  });

  factory UserScope.fromJson(Map<String, dynamic> json) => UserScope(
    kind: json['kind'] == 'branch' ? ScopeKind.branch : ScopeKind.geo,
    id: json['id'] as String,
    name: json['name'] as String,
    fullName: json['full_name'] as String? ?? json['name'] as String,
  );

  final ScopeKind kind;
  final String id;
  final String name;
  final String fullName;

  @override
  bool operator ==(Object other) =>
      other is UserScope && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// Codes are 2 to 20 capital letters, numbers, - or _ (checked again by the
/// database).
bool isValidBranchCode(String code) =>
    RegExp(r'^[A-Z0-9][A-Z0-9_-]{1,19}$').hasMatch(code.trim().toUpperCase());

/// Splits "380008, 380009" into a clean list.
List<String> parsePostalCodes(String text) => [
  for (final p in text.split(RegExp(r'[,\s]+')))
    if (p.trim().isNotEmpty) p.trim(),
];
