// Categories, Sants and seva types, and their links to a devotee.

DateTime _date(Object? v) => DateTime.parse(v as String).toLocal();
DateTime? _dateOrNull(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

/// A devotee category (Good, Better, Best, Fresher, or one an admin added).
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.isActive,
    this.nameGu,
    this.devoteeCount,
  });

  factory Category.fromJson(Map<String, dynamic> j) => Category(
    id: j['id'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    sortOrder: j['sort_order'] as int,
    isActive: j['is_active'] as bool,
    devoteeCount: j['devotee_count'] as int?,
  );

  final String id;
  final String name;
  final String? nameGu;
  final int sortOrder;
  final bool isActive;

  /// Devotees in this category now; null for users who work in some areas
  /// only, so a count never reaches beyond their areas.
  final int? devoteeCount;
}

/// One stretch of time a devotee had a category.
class CategoryAssignment {
  const CategoryAssignment({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.validFrom,
    this.nameGu,
    this.validTo,
    this.reason,
    this.endReason,
    this.assignedBy,
  });

  factory CategoryAssignment.fromJson(Map<String, dynamic> j) =>
      CategoryAssignment(
        id: j['assignment_id'] as String,
        categoryId: j['category_id'] as String,
        name: j['name'] as String,
        nameGu: j['name_gu'] as String?,
        validFrom: _date(j['valid_from']),
        validTo: _dateOrNull(j['valid_to']),
        reason: j['reason'] as String?,
        endReason: j['end_reason'] as String?,
        assignedBy: j['assigned_by'] as String?,
      );

  final String id;
  final String categoryId;
  final String name;
  final String? nameGu;
  final DateTime validFrom;
  final DateTime? validTo;
  final String? reason;
  final String? endReason;
  final String? assignedBy;

  bool get isOpen => validTo == null;
}

/// A devotee's category and its history. The server sends nothing (and the
/// repository returns null) when the user may not see it.
class CategoryInfo {
  const CategoryInfo({
    required this.history,
    required this.canChange,
    this.current,
  });

  factory CategoryInfo.fromJson(Map<String, dynamic> j) => CategoryInfo(
    current: j['current'] == null
        ? null
        : CategoryAssignment.fromJson(j['current'] as Map<String, dynamic>),
    history: [
      for (final h in (j['history'] as List? ?? const []))
        CategoryAssignment.fromJson(h as Map<String, dynamic>),
    ],
    canChange: j['can_change'] as bool? ?? false,
  );

  final CategoryAssignment? current;
  final List<CategoryAssignment> history;
  final bool canChange;
}

/// Where a Sant's photo and its thumbnail are stored.
class SantPhoto {
  const SantPhoto({required this.path, required this.thumbPath});

  static SantPhoto? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return SantPhoto(
      path: json['path'] as String,
      thumbPath: json['thumb_path'] as String,
    );
  }

  final String path;
  final String thumbPath;
}

/// A branch a Sant is (or was) linked to.
class SantBranch {
  const SantBranch({
    required this.id,
    required this.branchId,
    required this.name,
    required this.validFrom,
    this.nameGu,
    this.validTo,
  });

  factory SantBranch.fromJson(Map<String, dynamic> j) => SantBranch(
    id: j['sant_branch_id'] as String,
    branchId: j['branch_id'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    validFrom: _date(j['valid_from']),
    validTo: _dateOrNull(j['valid_to']),
  );

  final String id;
  final String branchId;
  final String name;
  final String? nameGu;
  final DateTime validFrom;
  final DateTime? validTo;

  bool get isOpen => validTo == null;
}

class Sant {
  const Sant({
    required this.id,
    required this.name,
    required this.isActive,
    this.title,
    this.nameGu,
    this.notes,
    this.photo,
    this.branches = const [],
  });

  factory Sant.fromJson(Map<String, dynamic> j) => Sant(
    id: j['id'] as String,
    title: j['title'] as String?,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    notes: j['notes'] as String?,
    isActive: j['is_active'] as bool,
    photo: SantPhoto.fromJson(j['photo']),
    branches: [
      for (final b in (j['branches'] as List? ?? const []))
        SantBranch.fromJson(b as Map<String, dynamic>),
    ],
  );

  final String id;
  final String? title;
  final String name;
  final String? nameGu;

  /// Admin notes; only sent to users who manage Sants.
  final String? notes;
  final bool isActive;
  final SantPhoto? photo;

  /// The branches the Sant is linked to now.
  final List<SantBranch> branches;
}

/// The name with the title in front, in the user's language.
String santDisplayName({
  required String name,
  String? nameGu,
  String? title,
  required String lang,
}) {
  final n = lang == 'gu' && nameGu != null && nameGu.isNotEmpty ? nameGu : name;
  return title == null || title.isEmpty ? n : '$title $n';
}

class SevaType {
  const SevaType({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.isActive,
    this.nameGu,
  });

  factory SevaType.fromJson(Map<String, dynamic> j) => SevaType(
    id: j['id'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    sortOrder: j['sort_order'] as int,
    isActive: j['is_active'] as bool,
  );

  final String id;
  final String name;
  final String? nameGu;
  final int sortOrder;
  final bool isActive;
}

/// How much a devotee can do in a seva. Optional.
enum SevaLevel {
  canHelp('can_help'),
  experienced('experienced');

  const SevaLevel(this.code);

  final String code;

  static SevaLevel? fromCode(Object? code) =>
      SevaLevel.values.where((l) => l.code == code).firstOrNull;
}

/// A devotee's link to a Sant, open or ended.
class DevoteeSant {
  const DevoteeSant({
    required this.linkId,
    required this.santId,
    required this.name,
    required this.isActive,
    required this.validFrom,
    this.title,
    this.nameGu,
    this.photo,
    this.validTo,
    this.endReason,
  });

  factory DevoteeSant.fromJson(Map<String, dynamic> j) => DevoteeSant(
    linkId: j['link_id'] as String,
    santId: j['sant_id'] as String,
    title: j['title'] as String?,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    isActive: j['is_active'] as bool,
    photo: SantPhoto.fromJson(j['photo']),
    validFrom: _date(j['valid_from']),
    validTo: _dateOrNull(j['valid_to']),
    endReason: j['end_reason'] as String?,
  );

  final String linkId;
  final String santId;
  final String? title;
  final String name;
  final String? nameGu;
  final bool isActive;
  final SantPhoto? photo;
  final DateTime validFrom;
  final DateTime? validTo;
  final String? endReason;

  bool get isOpen => validTo == null;
}

/// A devotee's seva, open or ended.
class DevoteeSeva {
  const DevoteeSeva({
    required this.linkId,
    required this.sevaTypeId,
    required this.name,
    required this.validFrom,
    this.nameGu,
    this.level,
    this.validTo,
    this.endReason,
  });

  factory DevoteeSeva.fromJson(Map<String, dynamic> j) => DevoteeSeva(
    linkId: j['link_id'] as String,
    sevaTypeId: j['seva_type_id'] as String,
    name: j['name'] as String,
    nameGu: j['name_gu'] as String?,
    level: SevaLevel.fromCode(j['level']),
    validFrom: _date(j['valid_from']),
    validTo: _dateOrNull(j['valid_to']),
    endReason: j['end_reason'] as String?,
  );

  final String linkId;
  final String sevaTypeId;
  final String name;
  final String? nameGu;
  final SevaLevel? level;
  final DateTime validFrom;
  final DateTime? validTo;
  final String? endReason;

  bool get isOpen => validTo == null;
}

class SantSevaInfo {
  const SantSevaInfo({
    required this.sants,
    required this.sevas,
    required this.canEdit,
  });

  factory SantSevaInfo.fromJson(Map<String, dynamic> j) => SantSevaInfo(
    sants: [
      for (final s in (j['sants'] as List? ?? const []))
        DevoteeSant.fromJson(s as Map<String, dynamic>),
    ],
    sevas: [
      for (final s in (j['sevas'] as List? ?? const []))
        DevoteeSeva.fromJson(s as Map<String, dynamic>),
    ],
    canEdit: j['can_edit'] as bool? ?? false,
  );

  final List<DevoteeSant> sants;
  final List<DevoteeSeva> sevas;
  final bool canEdit;

  bool get isEmpty => sants.isEmpty && sevas.isEmpty;
}

const santPhotoBucket = 'sant-photos';
