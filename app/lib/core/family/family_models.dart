// Relationships between devotees and marriages. The server decides
// who may see what; these classes only read what it sends.

import '../geo/geo_models.dart' show localName;

DateTime? _dateOrNull(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// A date as the server takes it (yyyy-mm-dd), or null.
String? isoDate(DateTime? d) => d == null ? null : _iso(d);

/// A kind of relationship, such as father or daughter. "A is the `type` of
/// B"; [fromGender] is the gender A must have, if any. The reverse is the
/// type B has towards A, chosen by B's gender.
class RelationshipType {
  const RelationshipType({
    required this.id,
    required this.code,
    required this.labelEn,
    required this.kind,
    required this.sortOrder,
    required this.isActive,
    required this.isSystem,
    this.labelGu,
    this.fromGender,
    this.inverseMaleId,
    this.inverseFemaleId,
  });

  factory RelationshipType.fromJson(Map<String, dynamic> j) => RelationshipType(
    id: j['id'] as String,
    code: j['code'] as String,
    labelEn: j['label_en'] as String,
    labelGu: j['label_gu'] as String?,
    fromGender: j['from_gender'] as String?,
    inverseMaleId: j['inverse_male_id'] as String?,
    inverseFemaleId: j['inverse_female_id'] as String?,
    kind: j['kind'] as String? ?? 'other',
    sortOrder: j['sort_order'] as int? ?? 0,
    isActive: j['is_active'] as bool? ?? true,
    isSystem: j['is_system'] as bool? ?? false,
  );

  final String id;
  final String code;
  final String labelEn;
  final String? labelGu;
  final String? fromGender;
  final String? inverseMaleId;
  final String? inverseFemaleId;
  final String kind;
  final int sortOrder;
  final bool isActive;

  /// Built in: only the names can change.
  final bool isSystem;

  String label(String lang) => localName(labelEn, labelGu, lang);

  /// Whether a person of [gender] can be this relation of someone.
  bool fitsGender(String? gender) =>
      fromGender == null || gender == null || fromGender == gender;
}

/// A devotee as the family screens show them. Someone outside the user's
/// areas comes with their name, life status and branch only
/// ([inScope] false); their profile does not open.
class FamilyPerson {
  const FamilyPerson({
    required this.id,
    required this.code,
    required this.fullName,
    required this.gender,
    required this.inScope,
    this.fullNameGu,
    this.lifeStatus = 'alive',
    this.recordStatus = 'active',
    this.branchName,
    this.branchNameGu,
  });

  factory FamilyPerson.fromJson(Map<String, dynamic> j) => FamilyPerson(
    id: j['id'] as String,
    code: j['devotee_code'] as String? ?? '',
    fullName: j['full_name'] as String? ?? '',
    fullNameGu: j['full_name_gu'] as String?,
    gender: j['gender'] as String? ?? 'male',
    lifeStatus: j['life_status'] as String? ?? 'alive',
    recordStatus: j['record_status'] as String? ?? 'active',
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    inScope: j['in_scope'] as bool? ?? false,
  );

  final String id;
  final String code;
  final String fullName;
  final String? fullNameGu;
  final String gender;
  final String lifeStatus;
  final String recordStatus;
  final String? branchName;
  final String? branchNameGu;
  final bool inScope;

  bool get isDeceased => lifeStatus == 'deceased';
  bool get isArchived => recordStatus == 'archived';

  String name(String lang) => localName(fullName, fullNameGu, lang);

  String? branch(String lang) =>
      branchName == null ? null : localName(branchName!, branchNameGu, lang);
}

/// "[person] is the [label] of this devotee", entered by someone.
class RelationshipLink {
  const RelationshipLink({
    required this.relationshipId,
    required this.code,
    required this.kind,
    required this.labelEn,
    required this.person,
    this.labelGu,
    this.validFrom,
    this.validTo,
    this.endKind,
    this.endReason,
    this.endedBy,
  });

  factory RelationshipLink.fromJson(Map<String, dynamic> j) => RelationshipLink(
    relationshipId: j['relationship_id'] as String,
    code: j['code'] as String,
    kind: j['kind'] as String? ?? 'other',
    labelEn: j['label_en'] as String,
    labelGu: j['label_gu'] as String?,
    validFrom: _dateOrNull(j['valid_from']),
    validTo: _dateOrNull(j['valid_to']),
    endKind: j['end_kind'] as String?,
    endReason: j['end_reason'] as String?,
    endedBy: j['ended_by'] as String?,
    person: FamilyPerson.fromJson(j['person'] as Map<String, dynamic>),
  );

  final String relationshipId;
  final String code;
  final String kind;
  final String labelEn;
  final String? labelGu;
  final DateTime? validFrom;
  final DateTime? validTo;

  /// 'ended' (a divorce, say) or 'mistake' (entered wrongly).
  final String? endKind;
  final String? endReason;
  final String? endedBy;
  final FamilyPerson person;

  String label(String lang) => localName(labelEn, labelGu, lang);
}

/// A relation worked out from the entered ones, such as a grandparent.
class DerivedLink {
  const DerivedLink({
    required this.code,
    required this.labelEn,
    required this.person,
    this.labelGu,
    this.viaName,
    this.viaNameGu,
  });

  factory DerivedLink.fromJson(Map<String, dynamic> j) => DerivedLink(
    code: j['code'] as String,
    labelEn: j['label_en'] as String,
    labelGu: j['label_gu'] as String?,
    viaName: j['via_name'] as String?,
    viaNameGu: j['via_name_gu'] as String?,
    person: FamilyPerson.fromJson(j['person'] as Map<String, dynamic>),
  );

  final String code;
  final String labelEn;
  final String? labelGu;
  final String? viaName;
  final String? viaNameGu;
  final FamilyPerson person;

  String label(String lang) => localName(labelEn, labelGu, lang);

  String? via(String lang) =>
      viaName == null ? null : localName(viaName!, viaNameGu, lang);
}

/// The relatives part of a devotee's profile.
class DevoteeFamily {
  const DevoteeFamily({
    required this.relationships,
    required this.derived,
    required this.history,
    required this.canManage,
  });

  factory DevoteeFamily.fromJson(Map<String, dynamic> j) => DevoteeFamily(
    relationships: [
      for (final r in j['relationships'] as List? ?? const [])
        RelationshipLink.fromJson(r as Map<String, dynamic>),
    ],
    derived: [
      for (final r in j['derived'] as List? ?? const [])
        DerivedLink.fromJson(r as Map<String, dynamic>),
    ],
    history: [
      for (final r in j['history'] as List? ?? const [])
        RelationshipLink.fromJson(r as Map<String, dynamic>),
    ],
    canManage: j['can_manage'] as bool? ?? false,
  );

  final List<RelationshipLink> relationships;
  final List<DerivedLink> derived;

  /// Relationships that have ended, with why.
  final List<RelationshipLink> history;
  final bool canManage;

  bool get isEmpty =>
      relationships.isEmpty && derived.isEmpty && history.isEmpty;

  /// The current husband or wife, if any.
  RelationshipLink? get spouse =>
      relationships.where((r) => r.kind == 'spouse').firstOrNull;
}

/// Everything the marriage step needs.
class MarriageRequest {
  const MarriageRequest({
    required this.brideId,
    required this.groomId,
    required this.brideMoves,
    this.marriageDate,
    this.newBranchId,
  });

  final String brideId;
  final String groomId;
  final DateTime? marriageDate;

  /// True when the bride moves to the groom's home (the usual case).
  final bool brideMoves;

  /// The branch the moving spouse moves to, if it changes.
  final String? newBranchId;

  String get moverId => brideMoves ? brideId : groomId;
}
