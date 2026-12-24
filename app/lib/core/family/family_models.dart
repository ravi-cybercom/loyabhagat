// Families, relationships between devotees and marriages. The server decides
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

/// One address line shown for a family member.
class PersonAddress {
  const PersonAddress({
    required this.fullAddress,
    this.place,
    this.placeGu,
    this.validFrom,
    this.validTo,
  });

  static PersonAddress? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return PersonAddress(
      fullAddress: json['full_address'] as String? ?? '',
      place: json['place'] as String?,
      placeGu: json['place_gu'] as String?,
      validFrom: _dateOrNull(json['valid_from']),
      validTo: _dateOrNull(json['valid_to']),
    );
  }

  final String fullAddress;
  final String? place;
  final String? placeGu;
  final DateTime? validFrom;
  final DateTime? validTo;

  String text(String lang) {
    final p = place == null ? null : localName(place!, placeGu, lang);
    return [fullAddress, if (p != null && p.isNotEmpty) p].join(', ');
  }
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
    this.currentAddress,
    this.previousAddress,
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
    currentAddress: PersonAddress.fromJson(j['current_address']),
    previousAddress: PersonAddress.fromJson(j['previous_address']),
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
  final PersonAddress? currentAddress;
  final PersonAddress? previousAddress;

  bool get isDeceased => lifeStatus == 'deceased';
  bool get isArchived => recordStatus == 'archived';

  String name(String lang) => localName(fullName, fullNameGu, lang);

  String? branch(String lang) =>
      branchName == null ? null : localName(branchName!, branchNameGu, lang);
}

/// How one person is related to another: entered, or worked out through
/// someone (a grandparent through a parent, say).
class Relation {
  const Relation({
    required this.code,
    this.labelEn,
    this.labelGu,
    this.derived = false,
    this.viaName,
    this.viaNameGu,
  });

  static Relation? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return Relation(
      code: json['code'] as String,
      labelEn: json['label_en'] as String?,
      labelGu: json['label_gu'] as String?,
      derived: json['derived'] as bool? ?? false,
      viaName: json['via_name'] as String?,
      viaNameGu: json['via_name_gu'] as String?,
    );
  }

  final String code;
  final String? labelEn;
  final String? labelGu;
  final bool derived;
  final String? viaName;
  final String? viaNameGu;

  bool get isSelf => code == 'self';

  String label(String lang) =>
      labelEn == null ? code : localName(labelEn!, labelGu, lang);

  String? via(String lang) =>
      viaName == null ? null : localName(viaName!, viaNameGu, lang);
}

/// A family a devotee belongs (or belonged) to, seen from the devotee.
class Membership {
  const Membership({
    required this.membershipId,
    required this.familyId,
    required this.familyCode,
    required this.familyName,
    required this.membershipType,
    required this.isPrimary,
    required this.inScope,
    this.familyNameGu,
    this.branchName,
    this.branchNameGu,
    this.validFrom,
    this.validTo,
    this.reason,
    this.endReason,
  });

  factory Membership.fromJson(Map<String, dynamic> j) => Membership(
    membershipId: j['membership_id'] as String,
    familyId: j['family_id'] as String,
    familyCode: j['family_code'] as String,
    familyName: j['family_name'] as String,
    familyNameGu: j['family_name_gu'] as String?,
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    membershipType: j['membership_type'] as String,
    isPrimary: j['is_primary'] as bool? ?? false,
    validFrom: _dateOrNull(j['valid_from']),
    validTo: _dateOrNull(j['valid_to']),
    reason: j['reason'] as String?,
    endReason: j['end_reason'] as String?,
    inScope: j['in_scope'] as bool? ?? false,
  );

  final String membershipId;
  final String familyId;
  final String familyCode;
  final String familyName;
  final String? familyNameGu;
  final String? branchName;
  final String? branchNameGu;
  final String membershipType;
  final bool isPrimary;
  final DateTime? validFrom;
  final DateTime? validTo;
  final String? reason;
  final String? endReason;
  final bool inScope;

  bool get isOpen => validTo == null;

  String name(String lang) => localName(familyName, familyNameGu, lang);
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

/// The family part of a devotee's profile.
class DevoteeFamily {
  const DevoteeFamily({
    required this.memberships,
    required this.relationships,
    required this.derived,
    required this.history,
    required this.canManage,
  });

  factory DevoteeFamily.fromJson(Map<String, dynamic> j) => DevoteeFamily(
    memberships: [
      for (final m in j['memberships'] as List? ?? const [])
        Membership.fromJson(m as Map<String, dynamic>),
    ],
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

  final List<Membership> memberships;
  final List<RelationshipLink> relationships;
  final List<DerivedLink> derived;

  /// Relationships that have ended, with why.
  final List<RelationshipLink> history;
  final bool canManage;

  Iterable<Membership> get currentFamilies =>
      memberships.where((m) => m.isOpen);

  Iterable<Membership> get pastFamilies => memberships.where((m) => !m.isOpen);

  bool get isEmpty =>
      memberships.isEmpty &&
      relationships.isEmpty &&
      derived.isEmpty &&
      history.isEmpty;

  /// The current husband or wife, if any.
  RelationshipLink? get spouse =>
      relationships.where((r) => r.kind == 'spouse').firstOrNull;
}

/// One row of the family list.
class FamilySummary {
  const FamilySummary({
    required this.id,
    required this.code,
    required this.name,
    required this.memberCount,
    this.nameGu,
    this.branchId,
    this.branchName,
    this.branchNameGu,
    this.headName,
  });

  factory FamilySummary.fromJson(Map<String, dynamic> j) => FamilySummary(
    id: j['id'] as String,
    code: j['family_code'] as String,
    name: j['family_name'] as String,
    nameGu: j['family_name_gu'] as String?,
    branchId: j['home_branch_id'] as String?,
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    memberCount: (j['member_count'] as num?)?.toInt() ?? 0,
    headName: j['head_name'] as String?,
  );

  final String id;
  final String code;
  final String name;
  final String? nameGu;
  final String? branchId;
  final String? branchName;
  final String? branchNameGu;
  final int memberCount;
  final String? headName;

  String displayName(String lang) => localName(name, nameGu, lang);
}

/// A page of families and how many match in all.
class FamilyPage {
  const FamilyPage({required this.items, required this.total});

  final List<FamilySummary> items;
  final int total;
}

/// A current member of a family, with how they are related to the person
/// the family is seen from (the head, unless another member was chosen).
class FamilyMember {
  const FamilyMember({
    required this.membershipId,
    required this.membershipType,
    required this.isPrimary,
    required this.person,
    this.validFrom,
    this.validTo,
    this.reason,
    this.endReason,
    this.endedBy,
    this.relation,
  });

  factory FamilyMember.fromJson(Map<String, dynamic> j) => FamilyMember(
    membershipId: j['membership_id'] as String,
    membershipType: j['membership_type'] as String,
    isPrimary: j['is_primary'] as bool? ?? false,
    validFrom: _dateOrNull(j['valid_from']),
    validTo: _dateOrNull(j['valid_to']),
    reason: j['reason'] as String?,
    endReason: j['end_reason'] as String?,
    endedBy: j['ended_by'] as String?,
    person: FamilyPerson.fromJson(j['person'] as Map<String, dynamic>),
    relation: Relation.fromJson(j['relation']),
  );

  final String membershipId;

  /// birth, marriage, adoption or other.
  final String membershipType;

  /// Whether this is the family the person is counted under today.
  final bool isPrimary;
  final DateTime? validFrom;
  final DateTime? validTo;
  final String? reason;
  final String? endReason;
  final String? endedBy;
  final FamilyPerson person;
  final Relation? relation;
}

/// A family with its members and the members who have left.
class FamilyDetail {
  const FamilyDetail({
    required this.id,
    required this.code,
    required this.name,
    required this.members,
    required this.history,
    required this.canManage,
    this.nameGu,
    this.branchId,
    this.branchName,
    this.branchNameGu,
    this.headDevoteeId,
    this.notes,
    this.forDevoteeId,
  });

  factory FamilyDetail.fromJson(Map<String, dynamic> j) => FamilyDetail(
    id: j['id'] as String,
    code: j['family_code'] as String,
    name: j['family_name'] as String,
    nameGu: j['family_name_gu'] as String?,
    branchId: j['home_branch_id'] as String?,
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    headDevoteeId: j['head_devotee_id'] as String?,
    notes: j['notes'] as String?,
    forDevoteeId: j['for_devotee_id'] as String?,
    canManage: j['can_manage'] as bool? ?? false,
    members: [
      for (final m in j['members'] as List? ?? const [])
        FamilyMember.fromJson(m as Map<String, dynamic>),
    ],
    history: [
      for (final m in j['history'] as List? ?? const [])
        FamilyMember.fromJson(m as Map<String, dynamic>),
    ],
  );

  final String id;
  final String code;
  final String name;
  final String? nameGu;
  final String? branchId;
  final String? branchName;
  final String? branchNameGu;
  final String? headDevoteeId;
  final String? notes;
  final String? forDevoteeId;
  final bool canManage;
  final List<FamilyMember> members;
  final List<FamilyMember> history;

  String displayName(String lang) => localName(name, nameGu, lang);

  FamilyMember? get head =>
      members.where((m) => m.person.id == headDevoteeId).firstOrNull;
}

/// What happens to the families when a marriage is recorded.
enum MarriageFamilyMode {
  /// The moving spouse joins an existing family (usually the other
  /// spouse's) as their main family.
  join('join'),

  /// The couple starts a new family together.
  newFamily('new'),

  /// No family changes.
  none('none');

  const MarriageFamilyMode(this.code);
  final String code;
}

/// Everything the marriage step needs.
class MarriageRequest {
  const MarriageRequest({
    required this.brideId,
    required this.groomId,
    required this.brideMoves,
    required this.familyMode,
    this.marriageDate,
    this.familyId,
    this.newFamilyName,
    this.newFamilyNameGu,
    this.newFamilyBranchId,
    this.newBranchId,
  });

  final String brideId;
  final String groomId;
  final DateTime? marriageDate;

  /// True when the bride moves to the groom's family (the usual case).
  final bool brideMoves;
  final MarriageFamilyMode familyMode;
  final String? familyId;
  final String? newFamilyName;
  final String? newFamilyNameGu;
  final String? newFamilyBranchId;

  /// The branch the moving spouse moves to, if it changes.
  final String? newBranchId;

  String get moverId => brideMoves ? brideId : groomId;
}
