import '../devotee/devotee_models.dart' show DevoteeDraft;
import 'family_models.dart';
import 'family_tree.dart';
import 'relative_draft.dart';

/// Relationships and marriages. The database decides who may see
/// or change each; this class only asks.
abstract interface class FamilyRepository {
  // Relationship types.
  Future<List<RelationshipType>> relationshipTypes({
    bool includeInactive = false,
  });
  Future<String> createRelationshipType({
    required String labelEn,
    String? labelGu,
    String? fromGender,
    String? inverseMaleId,
    String? inverseFemaleId,
  });
  Future<void> updateRelationshipType(
    String id, {
    required String labelEn,
    String? labelGu,
    String? fromGender,
    String? inverseMaleId,
    String? inverseFemaleId,
    required bool isActive,
  });

  // A devotee's relatives.
  Future<DevoteeFamily> devoteeFamily(String devoteeId);

  /// Everyone the devotee is connected to, and how.
  Future<FamilyTree> familyTree(String devoteeId);

  /// The signed-in devotee's own tree.
  Future<FamilyTree> myFamilyTree();

  /// "[fromId] is the [typeId] of [toId]"; the reverse is added too.
  Future<void> addRelationship({
    required String fromId,
    required String typeId,
    required String toId,
    DateTime? validFrom,
  });

  /// [kind] is 'ended' or 'mistake'. Both directions end together.
  Future<void> endRelationship(
    String relationshipId, {
    required String kind,
    required String reason,
    DateTime? on,
  });

  /// Saves a new devotee and their relatives in one step; returns the
  /// devotee's id. Nothing is saved if any part is refused.
  /// [linkTogether] also links the relatives to each other.
  Future<String> createDevoteeWithRelatives(
    DevoteeDraft draft,
    List<RelativeDraft> relatives, {
    required bool linkTogether,
  });

  /// Records a marriage in one step.
  Future<void> recordMarriage(MarriageRequest request);
}
