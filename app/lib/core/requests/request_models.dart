import '../geo/geo_models.dart';

/// Status of a registration or change request (core.change_request.status).
enum RequestStatus {
  pending('pending'),
  needsCorrection('needs_correction'),
  approved('approved'),
  rejected('rejected'),
  withdrawn('withdrawn');

  const RequestStatus(this.code);

  final String code;

  static RequestStatus fromCode(String? c) =>
      values.where((s) => s.code == c).firstOrNull ?? RequestStatus.pending;

  /// Whether the sender may still change or withdraw it.
  bool get isOpen => this == pending || this == needsCorrection;
}

enum RequestType {
  registration('registration'),
  profileUpdate('profile_update'),
  familyLink('family_link');

  const RequestType(this.code);

  final String code;

  static RequestType fromCode(String? c) =>
      values.where((s) => s.code == c).firstOrNull ?? RequestType.profileUpdate;
}

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

Map<String, dynamic> _map(Object? v) =>
    v is Map<String, dynamic> ? v : const <String, dynamic>{};

/// A relationship as the server names it ({code, label_en, label_gu}).
class RelationLabel {
  const RelationLabel({
    required this.code,
    required this.labelEn,
    this.labelGu,
  });

  static RelationLabel? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return RelationLabel(
      code: json['code'] as String,
      labelEn: json['label_en'] as String,
      labelGu: json['label_gu'] as String?,
    );
  }

  final String code;
  final String labelEn;
  final String? labelGu;

  String label(String lang) => localName(labelEn, labelGu, lang);
}

/// A request as the person who sent it sees it (registration, profile change
/// or family link).
class SentRequest {
  const SentRequest({
    required this.id,
    required this.type,
    required this.status,
    required this.proposed,
    required this.submittedAt,
    this.reviewNote,
    this.reviewedAt,
    this.geoUnitId,
    this.place,
    this.placeGu,
    this.branchId,
    this.branchName,
    this.branchNameGu,
    this.relationship,
  });

  factory SentRequest.fromJson(Map<String, dynamic> j) => SentRequest(
    id: j['id'] as String,
    type: RequestType.fromCode(j['request_type'] as String?),
    status: RequestStatus.fromCode(j['status'] as String?),
    proposed: _map(j['proposed']),
    submittedAt: DateTime.parse(j['submitted_at'] as String).toLocal(),
    reviewNote: j['review_note'] as String?,
    reviewedAt: _date(j['reviewed_at']),
    geoUnitId: j['geo_unit_id'] as String?,
    place: j['place'] as String?,
    placeGu: j['place_gu'] as String?,
    branchId: j['branch_id'] as String?,
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    relationship: RelationLabel.fromJson(j['relationship']),
  );

  final String id;
  final RequestType type;
  final RequestStatus status;

  /// What was asked for, as the server checked and stored it.
  final Map<String, dynamic> proposed;
  final DateTime submittedAt;

  /// The reviewer's message to the sender (what to fix, or why not).
  final String? reviewNote;
  final DateTime? reviewedAt;
  final String? geoUnitId;
  final String? place;
  final String? placeGu;
  final String? branchId;
  final String? branchName;
  final String? branchNameGu;

  /// Family links: how the relative is related to the sender.
  final RelationLabel? relationship;

  String fullName() => [
    proposed['first_name'],
    proposed['middle_name'],
    proposed['surname'],
  ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
}

/// A branch someone signing up may choose.
class BranchChoice {
  const BranchChoice({
    required this.id,
    required this.code,
    required this.name,
    this.nameGu,
  });

  factory BranchChoice.fromJson(Map<String, dynamic> j) => BranchChoice(
    id: j['id'] as String,
    code: j['code'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
  );

  final String id;
  final String code;
  final String name;
  final String? nameGu;

  String label(String lang) => localName(name, nameGu, lang);
}

/// What an applicant fills in on the registration form.
class RegistrationInput {
  const RegistrationInput({
    required this.firstName,
    required this.surname,
    required this.gender,
    required this.mobile,
    required this.geoUnitId,
    required this.ownership,
    required this.consentVersion,
    this.middleName,
    this.fatherName,
    this.dateOfBirth,
    this.email,
    this.fullAddress,
    this.landmark,
    this.postalCode,
    this.branchId,
    this.familyNote,
  });

  final String firstName;
  final String? middleName;
  final String surname;
  final String gender;
  final String? fatherName;
  final DateTime? dateOfBirth;
  final String mobile;
  final String? email;
  final String geoUnitId;
  final String ownership;
  final String? fullAddress;
  final String? landmark;
  final String? postalCode;
  final String? branchId;
  final String? familyNote;
  final String consentVersion;

  Map<String, dynamic> toJson() {
    String? clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    return {
      'first_name': firstName.trim(),
      'middle_name': ?clean(middleName),
      'surname': surname.trim(),
      'gender': gender,
      'father_name': ?clean(fatherName),
      if (dateOfBirth != null)
        'date_of_birth': dateOfBirth!.toIso8601String().substring(0, 10),
      'contacts': [
        {'type': 'mobile', 'value': mobile.trim(), 'is_primary': true},
        if (clean(email) != null) {'type': 'email', 'value': clean(email)},
      ],
      'address': {
        'house_ownership': ownership,
        'full_address': ?clean(fullAddress),
        'landmark': ?clean(landmark),
        'postal_code': ?clean(postalCode),
      },
      'family_note': ?clean(familyNote),
    };
  }
}

/// One row of the registration review list (REG-03).
class RegistrationRow {
  const RegistrationRow({
    required this.id,
    required this.fullName,
    required this.status,
    required this.submittedAt,
    this.gender,
    this.age,
    this.place,
    this.placeGu,
    this.branchName,
    this.mobile,
  });

  factory RegistrationRow.fromJson(Map<String, dynamic> j) => RegistrationRow(
    id: j['id'] as String,
    fullName: j['full_name'] as String,
    status: RequestStatus.fromCode(j['status'] as String?),
    submittedAt: DateTime.parse(j['submitted_at'] as String).toLocal(),
    gender: j['gender'] as String?,
    age: j['age'] as int?,
    place: j['place'] as String?,
    placeGu: j['place_gu'] as String?,
    branchName: j['branch_name'] as String?,
    mobile: j['primary_mobile'] as String?,
  );

  final String id;
  final String fullName;
  final RequestStatus status;
  final DateTime submittedAt;
  final String? gender;
  final int? age;
  final String? place;
  final String? placeGu;
  final String? branchName;
  final String? mobile;
}

/// A devotee who may be the same person as an applicant, or the relative in
/// a family link.
class MatchRow {
  const MatchRow({
    required this.id,
    required this.devoteeCode,
    required this.fullName,
    required this.hasSignIn,
    required this.reasons,
    this.fullNameGu,
    this.fatherName,
    this.gender,
    this.age,
    this.lifeStatus,
    this.branchName,
    this.mobile,
  });

  factory MatchRow.fromJson(Map<String, dynamic> j) => MatchRow(
    id: j['id'] as String,
    devoteeCode: j['devotee_code'] as String,
    fullName: j['full_name'] as String,
    fullNameGu: j['full_name_gu'] as String?,
    fatherName: j['father_name'] as String?,
    gender: j['gender'] as String?,
    age: j['age'] as int?,
    lifeStatus: j['life_status'] as String?,
    branchName: j['branch_name'] as String?,
    mobile: j['primary_mobile'] as String?,
    hasSignIn: j['has_sign_in'] as bool? ?? false,
    reasons: [for (final r in j['reasons'] as List? ?? const []) r as String],
  );

  final String id;
  final String devoteeCode;
  final String fullName;
  final String? fullNameGu;
  final String? fatherName;
  final String? gender;
  final int? age;
  final String? lifeStatus;
  final String? branchName;
  final String? mobile;
  final bool hasSignIn;

  /// Why it matched: phone, name, date_of_birth.
  final List<String> reasons;
}

/// A registration as a reviewer sees it (REG-04).
class RegistrationDetail {
  const RegistrationDetail({
    required this.request,
    required this.matches,
    required this.outsideMatches,
    required this.canReview,
    this.email,
    this.consentVersion,
    this.devoteeId,
    this.reviewedByName,
  });

  factory RegistrationDetail.fromJson(Map<String, dynamic> j) =>
      RegistrationDetail(
        request: SentRequest.fromJson(j),
        email: j['email'] as String?,
        consentVersion: j['consent_version'] as String?,
        devoteeId: j['devotee_id'] as String?,
        reviewedByName: j['reviewed_by_name'] as String?,
        matches: [
          for (final m in j['matches'] as List? ?? const [])
            MatchRow.fromJson(m as Map<String, dynamic>),
        ],
        outsideMatches: j['outside_matches'] as int? ?? 0,
        canReview: j['can_review'] as bool? ?? false,
      );

  final SentRequest request;
  final String? email;
  final String? consentVersion;
  final String? devoteeId;
  final String? reviewedByName;
  final List<MatchRow> matches;

  /// Strong matches outside the reviewer's areas (counted, not shown).
  final int outsideMatches;
  final bool canReview;
}

/// What a reviewer decides when approving a registration.
class RegistrationApproval {
  const RegistrationApproval({
    this.linkDevoteeId,
    this.branchId,
    this.relativeId,
    this.relationshipTypeId,
    this.note,
  });

  /// Link to this existing record instead of making a new one.
  final String? linkDevoteeId;
  final String? branchId;

  /// "The relative is given type of the applicant".
  final String? relativeId;
  final String? relationshipTypeId;
  final String? note;

  Map<String, dynamic> toJson() => {
    'duplicates_checked': true,
    'devotee_id': ?linkDevoteeId,
    'branch_id': ?branchId,
    'relative_id': ?relativeId,
    'relationship_type_id': ?relationshipTypeId,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

/// One row of the change request review list.
class ChangeRequestRow {
  const ChangeRequestRow({
    required this.id,
    required this.type,
    required this.devoteeId,
    required this.devoteeCode,
    required this.fullName,
    required this.status,
    required this.submittedAt,
    this.fullNameGu,
    this.branchName,
  });

  factory ChangeRequestRow.fromJson(Map<String, dynamic> j) => ChangeRequestRow(
    id: j['id'] as String,
    type: RequestType.fromCode(j['request_type'] as String?),
    devoteeId: j['devotee_id'] as String,
    devoteeCode: j['devotee_code'] as String,
    fullName: j['full_name'] as String,
    fullNameGu: j['full_name_gu'] as String?,
    branchName: j['branch_name'] as String?,
    status: RequestStatus.fromCode(j['status'] as String?),
    submittedAt: DateTime.parse(j['submitted_at'] as String).toLocal(),
  );

  final String id;
  final RequestType type;
  final String devoteeId;
  final String devoteeCode;
  final String fullName;
  final String? fullNameGu;
  final String? branchName;
  final RequestStatus status;
  final DateTime submittedAt;
}

/// One field of a profile change, before and after (REG-06).
class FieldChange {
  const FieldChange({required this.field, this.oldValue, this.newValue});

  factory FieldChange.fromJson(Map<String, dynamic> j) => FieldChange(
    field: j['field'] as String,
    oldValue: j['old'],
    newValue: j['new'],
  );

  final String field;
  final Object? oldValue;
  final Object? newValue;
}

/// A change request as a reviewer sees it.
class ChangeRequestDetail {
  const ChangeRequestDetail({
    required this.request,
    required this.devotee,
    required this.changes,
    required this.matches,
    required this.canReview,
    this.reviewedByName,
  });

  factory ChangeRequestDetail.fromJson(Map<String, dynamic> j) =>
      ChangeRequestDetail(
        request: SentRequest.fromJson(j),
        devotee: MatchRow.fromJson(_map(j['devotee'])),
        changes: [
          for (final c in j['changes'] as List? ?? const [])
            FieldChange.fromJson(c as Map<String, dynamic>),
        ],
        matches: [
          for (final m in j['matches'] as List? ?? const [])
            MatchRow.fromJson(m as Map<String, dynamic>),
        ],
        reviewedByName: j['reviewed_by_name'] as String?,
        canReview: j['can_review'] as bool? ?? false,
      );

  final SentRequest request;

  /// The devotee who asked.
  final MatchRow devotee;
  final List<FieldChange> changes;

  /// Family links: people who may be the relative.
  final List<MatchRow> matches;
  final String? reviewedByName;
  final bool canReview;
}

/// The signed-in devotee's own record (devotee Home).
class MyProfile {
  const MyProfile({
    required this.devotee,
    required this.addresses,
    required this.families,
  });

  factory MyProfile.fromJson(Map<String, dynamic> j) => MyProfile(
    devotee: _map(j['devotee']),
    addresses: [
      for (final a in j['addresses'] as List? ?? const [])
        a as Map<String, dynamic>,
    ],
    families: [
      for (final f in j['families'] as List? ?? const [])
        MyFamilyGroup.fromJson(f as Map<String, dynamic>),
    ],
  );

  /// As devotee_get returns it, without staff notes.
  final Map<String, dynamic> devotee;
  final List<Map<String, dynamic>> addresses;
  final List<MyFamilyGroup> families;

  String get fullName => devotee['full_name'] as String? ?? '';
  String? get fullNameGu => devotee['full_name_gu'] as String?;
  String? get devoteeCode => devotee['devotee_code'] as String?;

  /// The current home address, if any.
  Map<String, dynamic>? get home => addresses
      .where((a) => a['address_type'] == 'current_residential')
      .firstOrNull;
}

class MyFamilyGroup {
  const MyFamilyGroup({
    required this.id,
    required this.code,
    required this.name,
    required this.isPrimary,
    this.nameGu,
  });

  factory MyFamilyGroup.fromJson(Map<String, dynamic> j) => MyFamilyGroup(
    id: j['id'] as String,
    code: j['family_code'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    isPrimary: j['is_primary'] as bool? ?? false,
  );

  final String id;
  final String code;
  final String name;
  final String? nameGu;
  final bool isPrimary;

  String label(String lang) => localName(name, nameGu, lang);
}

/// A family member a devotee may see: no phone, address or photo.
class Relative {
  const Relative({
    required this.id,
    required this.fullName,
    required this.relationship,
    this.fullNameGu,
    this.gender,
    this.age,
    this.lifeStatus,
    this.branchName,
    this.branchNameGu,
  });

  factory Relative.fromJson(Map<String, dynamic> j) => Relative(
    id: j['id'] as String,
    fullName: j['full_name'] as String,
    fullNameGu: j['full_name_gu'] as String?,
    gender: j['gender'] as String?,
    age: j['age'] as int?,
    lifeStatus: j['life_status'] as String?,
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    relationship: RelationLabel.fromJson(j['relationship'])!,
  );

  final String id;
  final String fullName;
  final String? fullNameGu;
  final String? gender;
  final int? age;
  final String? lifeStatus;
  final String? branchName;
  final String? branchNameGu;
  final RelationLabel relationship;

  bool get isDeceased => lifeStatus == 'deceased';
}

class MyFamily {
  const MyFamily({
    required this.relatives,
    required this.families,
    required this.pendingLinks,
  });

  factory MyFamily.fromJson(Map<String, dynamic> j) => MyFamily(
    relatives: [
      for (final r in j['relatives'] as List? ?? const [])
        Relative.fromJson(r as Map<String, dynamic>),
    ],
    families: [
      for (final f in j['families'] as List? ?? const [])
        MyFamilyGroup.fromJson(f as Map<String, dynamic>),
    ],
    pendingLinks: [
      for (final p in j['pending_links'] as List? ?? const [])
        SentRequest.fromJson(p as Map<String, dynamic>),
    ],
  );

  final List<Relative> relatives;
  final List<MyFamilyGroup> families;
  final List<SentRequest> pendingLinks;
}

/// Requests waiting in the reviewer's areas.
class ReviewCounts {
  const ReviewCounts({required this.registrations, required this.changes});

  factory ReviewCounts.fromJson(Map<String, dynamic> j) => ReviewCounts(
    registrations: j['registrations'] as int? ?? 0,
    changes: j['changes'] as int? ?? 0,
  );

  static const zero = ReviewCounts(registrations: 0, changes: 0);

  final int registrations;
  final int changes;
}
