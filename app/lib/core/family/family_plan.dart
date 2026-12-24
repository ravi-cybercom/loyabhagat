// The family part of the add-devotee form: the relatives entered with a new
// devotee and the family they are all saved in. Sent to
// devotee_create_with_family, which saves everything or nothing.

import '../devotee/devotee_models.dart';
import 'family_models.dart';

/// A relative entered with a new devotee: someone already recorded
/// ([existing]) or someone saved together with them ([person]).
class RelativeDraft {
  const RelativeDraft.existing(
    this.type,
    DevoteeSummary this.existing, {
    this.families = const [],
  }) : person = null;

  const RelativeDraft.added(this.type, DevoteeDraft this.person)
    : existing = null,
      families = const [];

  /// "They are the devotee's [type]."
  final RelationshipType type;
  final DevoteeSummary? existing;
  final DevoteeDraft? person;

  /// The families an existing relative belongs to today.
  final List<Membership> families;

  String get name =>
      existing?.fullName ??
      [
        person!.firstName,
        person!.middleName,
        person!.surname,
      ].whereType<String>().where((s) => s.isNotEmpty).join(' ');

  String? get gender => existing?.gender ?? person?.gender;

  Membership? get mainFamily =>
      families.where((m) => m.isPrimary).firstOrNull ?? families.firstOrNull;

  Membership? get birthFamily =>
      families.where((m) => m.membershipType == 'birth').firstOrNull;

  Map<String, dynamic> toJson() => {
    'type_id': type.id,
    if (existing != null)
      'devotee_id': existing!.id
    else
      'devotee': person!.toJson(),
  };
}

/// Everything the family step of saving needs.
class FamilyPlan {
  const FamilyPlan({
    this.familyId,
    this.newFamilyName,
    this.newFamilyNameGu,
    this.membershipType,
    this.linkRelatives = false,
    this.relatives = const [],
  }) : assert((familyId == null) != (newFamilyName == null));

  /// The family to join, or null to start [newFamilyName].
  final String? familyId;
  final String? newFamilyName;
  final String? newFamilyNameGu;

  /// How the devotee belongs; worked out from the relatives when null.
  final String? membershipType;
  final bool linkRelatives;
  final List<RelativeDraft> relatives;

  Map<String, dynamic> toJson() => {
    'family_id': familyId,
    'new_family_name': newFamilyName,
    'new_family_name_gu': newFamilyNameGu,
    'membership_type': membershipType,
    'link_relatives': linkRelatives,
    'relatives': [for (final r in relatives) r.toJson()],
  };
}

/// The family a new devotee of [gender] most likely belongs to, going by the
/// [relatives] who are already in one; null when a new family fits better.
///
/// A woman with a husband goes to his family; everyone else goes to their
/// parents' or brothers' and sisters' family first. A brother, sister or
/// child counts by birth family, so a married sister does not pull her
/// brother into her husband's family.
Membership? suggestedFamily(List<RelativeDraft> relatives, String? gender) {
  const blood = ['parent', 'sibling', 'grandparent', 'child', 'grandchild'];
  const marriage = ['spouse', 'parent_in_law'];
  final order = [
    if (gender == 'female') ...marriage,
    ...blood,
    if (gender != 'female') ...marriage,
  ];
  for (final kind in order) {
    for (final r in relatives.where((r) => r.type.kind == kind)) {
      final byBirth = kind == 'sibling' || kind == 'child';
      final family = (byBirth ? r.birthFamily : null) ?? r.mainFamily;
      if (family != null) return family;
    }
  }
  return null;
}

/// Whether some of [relatives] can be linked to each other as well, the same
/// pairs as core.link_relatives_together in the database.
bool canLinkTogether(List<RelativeDraft> relatives) {
  int count(String kind) => relatives.where((r) => r.type.kind == kind).length;
  final parents = count('parent');
  final siblings = count('sibling');
  return parents > 1 ||
      siblings > 1 ||
      (parents > 0 && siblings > 0) ||
      (count('spouse') > 0 && count('child') > 0);
}
