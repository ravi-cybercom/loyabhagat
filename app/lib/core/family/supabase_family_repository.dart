import 'package:supabase_flutter/supabase_flutter.dart';

import '../devotee/devotee_models.dart' show DevoteeDraft;
import '../errors/app_exception.dart';
import 'family_models.dart';
import 'family_repository.dart';
import 'family_tree.dart';
import 'relative_draft.dart';

class SupabaseFamilyRepository implements FamilyRepository {
  SupabaseFamilyRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, Map<String, dynamic> params) =>
      _guard(() => _client.rpc<T>(fn, params: params));

  @override
  Future<List<RelationshipType>> relationshipTypes({
    bool includeInactive = false,
  }) async {
    final rows = await _rpc<List<dynamic>>('relationship_type_list', {
      'p_include_inactive': includeInactive,
    });
    return [
      for (final r in rows)
        RelationshipType.fromJson(r as Map<String, dynamic>),
    ];
  }

  @override
  Future<String> createRelationshipType({
    required String labelEn,
    String? labelGu,
    String? fromGender,
    String? inverseMaleId,
    String? inverseFemaleId,
  }) => _rpc<String>('admin_relationship_type_create', {
    'p_label_en': labelEn,
    'p_label_gu': labelGu,
    'p_from_gender': fromGender,
    'p_inverse_male_id': inverseMaleId,
    'p_inverse_female_id': inverseFemaleId,
  });

  @override
  Future<void> updateRelationshipType(
    String id, {
    required String labelEn,
    String? labelGu,
    String? fromGender,
    String? inverseMaleId,
    String? inverseFemaleId,
    required bool isActive,
  }) => _rpc<dynamic>('admin_relationship_type_update', {
    'p_id': id,
    'p_label_en': labelEn,
    'p_label_gu': labelGu,
    'p_from_gender': fromGender,
    'p_inverse_male_id': inverseMaleId,
    'p_inverse_female_id': inverseFemaleId,
    'p_is_active': isActive,
  });

  @override
  Future<DevoteeFamily> devoteeFamily(String devoteeId) async {
    final json = await _rpc<Map<String, dynamic>>('devotee_family', {
      'p_devotee_id': devoteeId,
    });
    return DevoteeFamily.fromJson(json);
  }

  @override
  Future<FamilyTree> familyTree(String devoteeId) async => FamilyTree.fromJson(
    await _rpc<Map<String, dynamic>>('family_tree', {
      'p_devotee_id': devoteeId,
    }),
  );

  @override
  Future<FamilyTree> myFamilyTree() async => FamilyTree.fromJson(
    await _rpc<Map<String, dynamic>>('my_family_tree', const {}),
  );

  @override
  Future<void> addRelationship({
    required String fromId,
    required String typeId,
    required String toId,
    DateTime? validFrom,
  }) => _rpc<dynamic>('devotee_add_relationship', {
    'p_from': fromId,
    'p_type_id': typeId,
    'p_to': toId,
    'p_valid_from': isoDate(validFrom),
  });

  @override
  Future<void> endRelationship(
    String relationshipId, {
    required String kind,
    required String reason,
    DateTime? on,
  }) => _rpc<dynamic>('devotee_end_relationship', {
    'p_relationship_id': relationshipId,
    'p_kind': kind,
    'p_reason': reason,
    'p_valid_to': isoDate(on),
  });

  @override
  Future<String> createDevoteeWithRelatives(
    DevoteeDraft draft,
    List<RelativeDraft> relatives, {
    required bool linkTogether,
  }) => _rpc<String>('devotee_create_with_relatives', {
    'p': draft.toJson(),
    'p_relatives': [for (final r in relatives) r.toJson()],
    'p_link_together': linkTogether,
  });

  @override
  Future<void> recordMarriage(MarriageRequest r) =>
      _rpc<dynamic>('devotee_record_marriage', {
        'p_bride': r.brideId,
        'p_groom': r.groomId,
        'p_marriage_date': isoDate(r.marriageDate),
        'p_mover': r.brideMoves ? 'bride' : 'groom',
        // The app keeps no named families; the server still could.
        'p_family_mode': 'none',
        'p_new_branch_id': r.newBranchId,
      });

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
