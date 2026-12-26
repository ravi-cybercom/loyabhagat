/// Devotee data as returned by the M4 database functions
/// (supabase/migrations/20261217130000_m4_devotee_core.sql).
library;

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

String? _iso(DateTime? d) => d?.toIso8601String().substring(0, 10);

/// One row of the devotee list.
class DevoteeSummary {
  const DevoteeSummary({
    required this.id,
    required this.code,
    required this.fullName,
    required this.gender,
    this.fullNameGu,
    this.fatherName,
    this.age,
    this.branchName,
    this.branchNameGu,
    this.primaryMobile,
    this.place,
    this.placeGu,
    this.livingAway = false,
    this.lifeStatus = 'alive',
    this.recordStatus = 'active',
  });

  factory DevoteeSummary.fromJson(Map<String, dynamic> j) => DevoteeSummary(
    id: j['id'] as String,
    code: j['devotee_code'] as String,
    fullName: j['full_name'] as String? ?? '',
    fullNameGu: j['full_name_gu'] as String?,
    fatherName: j['father_name'] as String?,
    gender: j['gender'] as String,
    age: (j['age'] as num?)?.toInt(),
    branchName: j['branch_name'] as String?,
    branchNameGu: j['branch_name_gu'] as String?,
    primaryMobile: j['primary_mobile'] as String?,
    place: j['place'] as String?,
    placeGu: j['place_gu'] as String?,
    livingAway: j['living_away'] as bool? ?? false,
    lifeStatus: j['life_status'] as String? ?? 'alive',
    recordStatus: j['record_status'] as String? ?? 'active',
  );

  final String id;
  final String code;
  final String fullName;
  final String? fullNameGu;
  final String? fatherName;
  final String gender;
  final int? age;
  final String? branchName;
  final String? branchNameGu;
  final String? primaryMobile;

  /// The area of the current home address, if any.
  final String? place;
  final String? placeGu;

  /// Has a current temporary address (staying away from home).
  final bool livingAway;
  final String lifeStatus;
  final String recordStatus;

  bool get isArchived => recordStatus == 'archived';
  bool get isDeceased => lifeStatus == 'deceased';
}

class DevoteePage {
  const DevoteePage(this.items, this.total);

  final List<DevoteeSummary> items;
  final int total;
}

enum ContactType {
  mobile,
  landline,
  email;

  static ContactType fromCode(String c) =>
      values.firstWhere((t) => t.name == c, orElse: () => mobile);

  bool get isPhone => this != email;
}

class Contact {
  const Contact({
    required this.type,
    required this.value,
    this.isWhatsapp = false,
    this.isPrimary = false,
    this.verificationStatus = 'unverified',
  });

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
    type: ContactType.fromCode(j['type'] as String),
    value: j['value'] as String,
    isWhatsapp: j['is_whatsapp'] as bool? ?? false,
    isPrimary: j['is_primary'] as bool? ?? false,
    verificationStatus: j['verification_status'] as String? ?? 'unverified',
  );

  final ContactType type;
  final String value;
  final bool isWhatsapp;
  final bool isPrimary;
  final String verificationStatus;

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'value': value,
    'is_whatsapp': isWhatsapp,
    'is_primary': isPrimary,
  };
}

enum VehicleType { car, bike, other }

class BranchAssignment {
  const BranchAssignment({
    required this.branchId,
    required this.code,
    required this.name,
    required this.validFrom,
    this.nameGu,
    this.validTo,
    this.reason,
  });

  factory BranchAssignment.fromJson(Map<String, dynamic> j) => BranchAssignment(
    branchId: j['branch_id'] as String,
    code: j['code'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    validFrom: DateTime.parse(j['valid_from'] as String).toLocal(),
    validTo: _date(j['valid_to']),
    reason: j['reason'] as String?,
  );

  final String branchId;
  final String code;
  final String name;
  final String? nameGu;
  final DateTime validFrom;
  final DateTime? validTo;
  final String? reason;
}

/// The full record shown on the profile and loaded into the edit form.
class DevoteeDetail {
  const DevoteeDetail({
    required this.id,
    required this.code,
    required this.personal,
    required this.fullName,
    this.fullNameGu,
    this.age,
    this.yearsAssociated,
    this.joinedThroughName,
    this.lifeStatus = 'alive',
    this.recordStatus = 'active',
    this.archiveReason,
    this.branch,
    this.branchHistory = const [],
    this.canEdit = false,
    this.canArchive = false,
  });

  factory DevoteeDetail.fromJson(Map<String, dynamic> j) => DevoteeDetail(
    id: j['id'] as String,
    code: j['devotee_code'] as String,
    fullName: j['full_name'] as String? ?? '',
    fullNameGu: j['full_name_gu'] as String?,
    personal: DevoteeDraft.fromJson(j),
    age: (j['age'] as num?)?.toInt(),
    yearsAssociated: (j['years_associated'] as num?)?.toInt(),
    joinedThroughName: j['joined_through_name'] as String?,
    lifeStatus: j['life_status'] as String? ?? 'alive',
    recordStatus: j['record_status'] as String? ?? 'active',
    archiveReason: j['archive_reason'] as String?,
    branch: j['branch'] == null
        ? null
        : BranchAssignment.fromJson(
            Map<String, dynamic>.from(j['branch'] as Map),
          ),
    branchHistory: [
      for (final b in j['branch_history'] as List<dynamic>? ?? const [])
        BranchAssignment.fromJson(Map<String, dynamic>.from(b as Map)),
    ],
    canEdit: j['can_edit'] as bool? ?? false,
    canArchive: j['can_archive'] as bool? ?? false,
  );

  final String id;
  final String code;
  final String fullName;
  final String? fullNameGu;

  /// The editable fields, in the same shape the form saves.
  final DevoteeDraft personal;
  final int? age;
  final int? yearsAssociated;
  final String? joinedThroughName;
  final String lifeStatus;
  final String recordStatus;
  final String? archiveReason;
  final BranchAssignment? branch;
  final List<BranchAssignment> branchHistory;
  final bool canEdit;
  final bool canArchive;

  bool get isArchived => recordStatus == 'archived';
}

/// The editable fields of a devotee, as sent to devotee_create and
/// devotee_update.
class DevoteeDraft {
  const DevoteeDraft({
    this.firstName = '',
    this.middleName,
    this.surname = '',
    this.firstNameGu,
    this.middleNameGu,
    this.surnameGu,
    this.fatherName,
    this.gender,
    this.dateOfBirth,
    this.dobIsApproximate = false,
    this.education,
    this.occupation,
    this.bloodGroup,
    this.joinedOn,
    this.joinedThroughId,
    this.joinedThroughText,
    this.notes,
    this.contacts = const [],
    this.languages = const [],
    this.vehicles = const {},
    this.branchId,
  });

  factory DevoteeDraft.fromJson(Map<String, dynamic> j) => DevoteeDraft(
    firstName: j['first_name'] as String? ?? '',
    middleName: j['middle_name'] as String?,
    surname: j['surname'] as String? ?? '',
    firstNameGu: j['first_name_gu'] as String?,
    middleNameGu: j['middle_name_gu'] as String?,
    surnameGu: j['surname_gu'] as String?,
    fatherName: j['father_name'] as String?,
    gender: j['gender'] as String?,
    dateOfBirth: _date(j['date_of_birth']),
    dobIsApproximate: j['dob_is_approximate'] as bool? ?? false,
    education: j['education'] as String?,
    occupation: j['occupation'] as String?,
    bloodGroup: j['blood_group'] as String?,
    joinedOn: _date(j['joined_sansthan_on']),
    joinedThroughId: j['joined_through_devotee_id'] as String?,
    joinedThroughText: j['joined_through_text'] as String?,
    notes: j['notes'] as String?,
    contacts: [
      for (final c in j['contacts'] as List<dynamic>? ?? const [])
        Contact.fromJson(Map<String, dynamic>.from(c as Map)),
    ],
    languages: [
      for (final l in j['languages'] as List<dynamic>? ?? const []) l as String,
    ],
    vehicles: {
      for (final v in j['vehicles'] as List<dynamic>? ?? const [])
        VehicleType.values.byName((v as Map)['type'] as String):
            (v['count'] as num).toInt(),
    },
  );

  final String firstName;
  final String? middleName;
  final String surname;
  final String? firstNameGu;
  final String? middleNameGu;
  final String? surnameGu;
  final String? fatherName;
  final String? gender;
  final DateTime? dateOfBirth;
  final bool dobIsApproximate;
  final String? education;
  final String? occupation;
  final String? bloodGroup;
  final DateTime? joinedOn;
  final String? joinedThroughId;
  final String? joinedThroughText;
  final String? notes;
  final List<Contact> contacts;
  final List<String> languages;
  final Map<VehicleType, int> vehicles;

  /// Only used when creating; a branch change has its own step.
  final String? branchId;

  Map<String, dynamic> toJson() => {
    'first_name': firstName,
    'middle_name': middleName,
    'surname': surname,
    'first_name_gu': firstNameGu,
    'middle_name_gu': middleNameGu,
    'surname_gu': surnameGu,
    'father_name': fatherName,
    'gender': gender,
    'date_of_birth': _iso(dateOfBirth),
    'dob_is_approximate': dobIsApproximate,
    'education': education,
    'occupation': occupation,
    'blood_group': bloodGroup,
    'joined_sansthan_on': _iso(joinedOn),
    'joined_through_devotee_id': joinedThroughId,
    'joined_through_text': joinedThroughText,
    'notes': notes,
    'contacts': [for (final c in contacts) c.toJson()],
    'languages': languages,
    'vehicles': [
      for (final e in vehicles.entries)
        if (e.value > 0) {'type': e.key.name, 'count': e.value},
    ],
    'branch_id': ?branchId,
  };
}

class LanguageOption {
  const LanguageOption(this.code, this.name, this.nameGu);

  factory LanguageOption.fromJson(Map<String, dynamic> j) => LanguageOption(
    j['code'] as String,
    j['name'] as String,
    j['name_gu'] as String,
  );

  final String code;
  final String name;
  final String nameGu;
}

class BranchOption {
  const BranchOption(this.id, this.code, this.name, this.nameGu);

  factory BranchOption.fromJson(Map<String, dynamic> j) => BranchOption(
    j['id'] as String,
    j['code'] as String,
    j['name'] as String,
    j['name_gu'] as String?,
  );

  final String id;
  final String code;
  final String name;
  final String? nameGu;
}

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Mirrors core.normalize_phone in the database: returns the number in
/// E.164 (+919876543210), or null if it is not a valid number. Numbers
/// without a country code are taken as Indian. The database checks again.
String? normalizePhone(String raw) {
  var v = raw.replaceAll(RegExp(r'[\s().-]'), '');
  if (v.startsWith('00')) v = '+${v.substring(2)}';
  if (!v.startsWith('+')) {
    if (RegExp(r'^0[1-9]\d{9}$').hasMatch(v)) {
      v = '+91${v.substring(1)}';
    } else if (RegExp(r'^[6-9]\d{9}$').hasMatch(v)) {
      v = '+91$v';
    } else if (RegExp(r'^91[6-9]\d{9}$').hasMatch(v)) {
      v = '+$v';
    } else {
      return null;
    }
  }
  return RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(v) ? v : null;
}

/// "+919876543210" shown as "+91 98765 43210"; other numbers unchanged.
String formatPhone(String e164) {
  final m = RegExp(r'^\+91(\d{5})(\d{5})$').firstMatch(e164);
  return m == null ? e164 : '+91 ${m[1]} ${m[2]}';
}
