// The relatives entered on the add-devotee form. Sent to
// devotee_create_with_relatives, which saves everything or nothing.

import '../devotee/devotee_models.dart';
import 'family_models.dart';

/// A relative entered with a new devotee: someone already recorded
/// ([existing]) or someone saved together with them ([person]).
class RelativeDraft {
  const RelativeDraft.existing(this.type, DevoteeSummary this.existing)
    : person = null;

  const RelativeDraft.added(this.type, DevoteeDraft this.person)
    : existing = null;

  /// "They are the devotee's [type]."
  final RelationshipType type;
  final DevoteeSummary? existing;
  final DevoteeDraft? person;

  String get name =>
      existing?.fullName ??
      [
        person!.firstName,
        person!.middleName,
        person!.surname,
      ].whereType<String>().where((s) => s.isNotEmpty).join(' ');

  String? get gender => existing?.gender ?? person?.gender;

  Map<String, dynamic> toJson() => {
    'type_id': type.id,
    if (existing != null)
      'devotee_id': existing!.id
    else
      'devotee': person!.toJson(),
  };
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
