/// Devotee search and filters as handled by public.devotee_find and the saved
/// filter functions (supabase/migrations/20261217190000_m10_search.sql).
library;

import 'devotee_models.dart';

/// Which life status the list shows. Deceased devotees are hidden unless
/// asked for (BR-23).
enum LifeFilter {
  alive('alive'),
  deceased('deceased'),
  any('any');

  const LifeFilter(this.code);

  final String code;

  static LifeFilter fromCode(String? c) =>
      values.firstWhere((v) => v.code == c, orElse: () => alive);
}

/// Address types a place filter can look at.
const addressTypeCodes = [
  'current_residential',
  'temporary',
  'permanent',
  'business',
];

/// Home ownership values (M13).
const ownershipCodes = ['owned', 'rented', 'family_owned', 'other', 'unknown'];

const bloodGroupCodes = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

const _unset = Object();

/// Every filter the devotee list can apply. Values inside one filter are
/// alternatives; different filters must all hold. [placeName] and
/// [familyName] are for showing only and are never sent.
class DevoteeFilters {
  const DevoteeFilters({
    this.query = '',
    this.life = LifeFilter.alive,
    this.archived = false,
    this.gender,
    this.ageMin,
    this.ageMax,
    this.branchIds = const {},
    this.placeId,
    this.placeName,
    this.addressTypes = const {},
    this.livingAway,
    this.bloodGroups = const {},
    this.languages = const {},
    this.santIds = const {},
    this.sevaTypeIds = const {},
    this.categoryIds = const {},
    this.association = const {},
    this.familyId,
    this.familyName,
    this.ownership = const {},
    this.outsideHomeCity,
  });

  factory DevoteeFilters.fromJson(Map<String, dynamic> j) {
    Set<String> set(String k) => {
      for (final v in j[k] as List? ?? const []) v as String,
    };
    return DevoteeFilters(
      query: j['q'] as String? ?? '',
      life: LifeFilter.fromCode(j['life'] as String?),
      archived: j['archived'] as bool? ?? false,
      gender: j['gender'] as String?,
      ageMin: (j['age_min'] as num?)?.toInt(),
      ageMax: (j['age_max'] as num?)?.toInt(),
      branchIds: set('branch_ids'),
      placeId: j['geo_unit_id'] as String?,
      addressTypes: set('address_types'),
      livingAway: j['living_away'] as bool?,
      bloodGroups: set('blood_groups'),
      languages: set('languages'),
      santIds: set('sant_ids'),
      sevaTypeIds: set('seva_type_ids'),
      categoryIds: set('category_ids'),
      association: set('association'),
      familyId: j['family_id'] as String?,
      ownership: set('ownership'),
      outsideHomeCity: j['outside_home_city'] as bool?,
    );
  }

  final String query;
  final LifeFilter life;
  final bool archived;
  final String? gender;
  final int? ageMin;
  final int? ageMax;
  final Set<String> branchIds;
  final String? placeId;
  final String? placeName;
  final Set<String> addressTypes;
  final bool? livingAway;
  final Set<String> bloodGroups;
  final Set<String> languages;
  final Set<String> santIds;
  final Set<String> sevaTypeIds;
  final Set<String> categoryIds;
  final Set<String> association;
  final String? familyId;
  final String? familyName;

  /// Home ownership of the current residential address (M13).
  final Set<String> ownership;

  /// True: the current home is in another city than the permanent address.
  final bool? outsideHomeCity;

  /// What the server receives: only the filters that are set. The list sends
  /// address types only with a place; the map ([forMap]) always sends them,
  /// because there they choose which pins to draw. The map does not use the
  /// ownership and outside home city filters, so they are not sent there.
  Map<String, dynamic> toJson({bool forMap = false}) {
    List<String> sorted(Set<String> s) => s.toList()..sort();
    final q = query.trim();
    return {
      if (q.isNotEmpty) 'q': q,
      if (life != LifeFilter.alive) 'life': life.code,
      if (archived) 'archived': true,
      'gender': ?gender,
      'age_min': ?ageMin,
      'age_max': ?ageMax,
      if (branchIds.isNotEmpty) 'branch_ids': sorted(branchIds),
      'geo_unit_id': ?placeId,
      if ((placeId != null || forMap) && addressTypes.isNotEmpty)
        'address_types': sorted(addressTypes),
      'living_away': ?livingAway,
      if (bloodGroups.isNotEmpty) 'blood_groups': sorted(bloodGroups),
      if (languages.isNotEmpty) 'languages': sorted(languages),
      if (santIds.isNotEmpty) 'sant_ids': sorted(santIds),
      if (sevaTypeIds.isNotEmpty) 'seva_type_ids': sorted(sevaTypeIds),
      if (categoryIds.isNotEmpty) 'category_ids': sorted(categoryIds),
      if (association.isNotEmpty) 'association': sorted(association),
      'family_id': ?familyId,
      if (!forMap && ownership.isNotEmpty) 'ownership': sorted(ownership),
      if (!forMap) 'outside_home_city': ?outsideHomeCity,
    };
  }

  bool get isEmpty => toJson().isEmpty;

  /// How many filters the filter screen has set (not the text, deceased or
  /// archived switches, which sit on the list itself).
  int get screenCount => [
    gender != null,
    ageMin != null || ageMax != null,
    branchIds.isNotEmpty,
    placeId != null,
    livingAway != null,
    bloodGroups.isNotEmpty,
    languages.isNotEmpty,
    santIds.isNotEmpty,
    sevaTypeIds.isNotEmpty,
    categoryIds.isNotEmpty,
    association.isNotEmpty,
    familyId != null,
    ownership.isNotEmpty,
    outsideHomeCity != null,
  ].where((x) => x).length;

  /// The same text, deceased and archived choices with every screen filter
  /// taken off.
  DevoteeFilters onlyListChoices() =>
      DevoteeFilters(query: query, life: life, archived: archived);

  DevoteeFilters copyWith({
    String? query,
    LifeFilter? life,
    bool? archived,
    Object? gender = _unset,
    Object? ageMin = _unset,
    Object? ageMax = _unset,
    Set<String>? branchIds,
    Object? placeId = _unset,
    Object? placeName = _unset,
    Set<String>? addressTypes,
    Object? livingAway = _unset,
    Set<String>? bloodGroups,
    Set<String>? languages,
    Set<String>? santIds,
    Set<String>? sevaTypeIds,
    Set<String>? categoryIds,
    Set<String>? association,
    Object? familyId = _unset,
    Object? familyName = _unset,
    Set<String>? ownership,
    Object? outsideHomeCity = _unset,
  }) => DevoteeFilters(
    query: query ?? this.query,
    life: life ?? this.life,
    archived: archived ?? this.archived,
    gender: identical(gender, _unset) ? this.gender : gender as String?,
    ageMin: identical(ageMin, _unset) ? this.ageMin : ageMin as int?,
    ageMax: identical(ageMax, _unset) ? this.ageMax : ageMax as int?,
    branchIds: branchIds ?? this.branchIds,
    placeId: identical(placeId, _unset) ? this.placeId : placeId as String?,
    placeName: identical(placeName, _unset)
        ? this.placeName
        : placeName as String?,
    addressTypes: addressTypes ?? this.addressTypes,
    livingAway: identical(livingAway, _unset)
        ? this.livingAway
        : livingAway as bool?,
    bloodGroups: bloodGroups ?? this.bloodGroups,
    languages: languages ?? this.languages,
    santIds: santIds ?? this.santIds,
    sevaTypeIds: sevaTypeIds ?? this.sevaTypeIds,
    categoryIds: categoryIds ?? this.categoryIds,
    association: association ?? this.association,
    familyId: identical(familyId, _unset) ? this.familyId : familyId as String?,
    familyName: identical(familyName, _unset)
        ? this.familyName
        : familyName as String?,
    ownership: ownership ?? this.ownership,
    outsideHomeCity: identical(outsideHomeCity, _unset)
        ? this.outsideHomeCity
        : outsideHomeCity as bool?,
  );
}

/// One page of search results. [next] is the cursor for the page after
/// (null on the last page); [total] comes with the first page only.
class DevoteeFindPage {
  const DevoteeFindPage(this.items, {this.next, this.total});

  factory DevoteeFindPage.fromJson(Map<String, dynamic> j) => DevoteeFindPage(
    [
      for (final r in j['rows'] as List? ?? const [])
        DevoteeSummary.fromJson(Map<String, dynamic>.from(r as Map)),
    ],
    next: j['next'] == null
        ? null
        : Map<String, dynamic>.from(j['next'] as Map),
    total: (j['total'] as num?)?.toInt(),
  );

  final List<DevoteeSummary> items;
  final Map<String, dynamic>? next;
  final int? total;
}

/// A filter set the user saved for themselves.
class SavedFilter {
  const SavedFilter({
    required this.id,
    required this.name,
    required this.filters,
  });

  factory SavedFilter.fromJson(Map<String, dynamic> j) => SavedFilter(
    id: j['id'] as String,
    name: j['name'] as String,
    filters: DevoteeFilters.fromJson(
      Map<String, dynamic>.from(j['filters'] as Map? ?? const {}),
    ),
  );

  final String id;
  final String name;
  final DevoteeFilters filters;
}
