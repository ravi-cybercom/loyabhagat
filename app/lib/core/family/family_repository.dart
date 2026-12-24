import '../devotee/devotee_models.dart' show DevoteeDraft;
import 'family_models.dart';
import 'family_plan.dart';

/// Families, relationships and marriages. The database decides who may see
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

  // A devotee's family.
  Future<DevoteeFamily> devoteeFamily(String devoteeId);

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

  // Families.
  Future<FamilyPage> families({
    String? query,
    String? branchId,
    int limit = 50,
    int offset = 0,
  });
  Future<FamilyDetail> family(String familyId, {String? forDevoteeId});
  Future<String> createFamily({
    required String name,
    String? nameGu,
    required String branchId,
    String? notes,
  });
  Future<void> updateFamily(
    String familyId, {
    required String name,
    String? nameGu,
    required String branchId,
    String? headDevoteeId,
    String? notes,
  });
  Future<void> addMember(
    String familyId,
    String devoteeId, {
    required String membershipType,
    DateTime? from,
    String? reason,
    bool? makePrimary,
  });
  Future<void> endMembership(
    String membershipId, {
    required String reason,
    DateTime? on,
  });
  Future<void> setPrimary(String membershipId);

  /// Saves a new devotee, their relatives and their family in one step;
  /// returns the devotee's id. Nothing is saved if any part is refused.
  Future<String> createDevoteeWithFamily(DevoteeDraft draft, FamilyPlan plan);

  /// Records a marriage in one step; returns the family the moving spouse
  /// joined or started, if any.
  Future<String?> recordMarriage(MarriageRequest request);
}
