import 'package:supabase_flutter/supabase_flutter.dart';

import '../devotee/devotee_models.dart' show DevoteeDraft;
import '../errors/app_exception.dart';
import 'family_models.dart';
import 'family_plan.dart';
import 'family_repository.dart';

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
  Future<FamilyPage> families({
    String? query,
    String? branchId,
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await _rpc<List<dynamic>>('family_list', {
      'p_query': query,
      'p_branch_id': branchId,
      'p_limit': limit,
      'p_offset': offset,
    });
    final items = [
      for (final r in rows) FamilySummary.fromJson(r as Map<String, dynamic>),
    ];
    final total = rows.isEmpty
        ? 0
        : ((rows.first as Map<String, dynamic>)['total_count'] as num).toInt();
    return FamilyPage(items: items, total: total);
  }

  @override
  Future<FamilyDetail> family(String familyId, {String? forDevoteeId}) async {
    final json = await _rpc<Map<String, dynamic>>('family_get', {
      'p_family_id': familyId,
      'p_for_devotee': forDevoteeId,
    });
    return FamilyDetail.fromJson(json);
  }

  @override
  Future<String> createFamily({
    required String name,
    String? nameGu,
    required String branchId,
    String? notes,
  }) => _rpc<String>('family_create', {
    'p_name': name,
    'p_name_gu': nameGu,
    'p_home_branch_id': branchId,
    'p_notes': notes,
  });

  @override
  Future<void> updateFamily(
    String familyId, {
    required String name,
    String? nameGu,
    required String branchId,
    String? headDevoteeId,
    String? notes,
  }) => _rpc<dynamic>('family_update', {
    'p_id': familyId,
    'p_name': name,
    'p_name_gu': nameGu,
    'p_home_branch_id': branchId,
    'p_head_devotee_id': headDevoteeId,
    'p_notes': notes,
  });

  @override
  Future<void> addMember(
    String familyId,
    String devoteeId, {
    required String membershipType,
    DateTime? from,
    String? reason,
    bool? makePrimary,
  }) => _rpc<dynamic>('family_add_member', {
    'p_family_id': familyId,
    'p_devotee_id': devoteeId,
    'p_membership_type': membershipType,
    'p_valid_from': isoDate(from),
    'p_reason': reason,
    'p_make_primary': makePrimary,
  });

  @override
  Future<void> endMembership(
    String membershipId, {
    required String reason,
    DateTime? on,
  }) => _rpc<dynamic>('family_end_membership', {
    'p_membership_id': membershipId,
    'p_reason': reason,
    'p_valid_to': isoDate(on),
  });

  @override
  Future<void> setPrimary(String membershipId) =>
      _rpc<dynamic>('family_set_primary', {'p_membership_id': membershipId});

  @override
  Future<String> createDevoteeWithFamily(
    DevoteeDraft draft,
    FamilyPlan plan,
  ) async {
    final json = await _rpc<Map<String, dynamic>>(
      'devotee_create_with_family',
      {'p': draft.toJson(), 'p_family': plan.toJson()},
    );
    return json['id'] as String;
  }

  @override
  Future<String?> recordMarriage(MarriageRequest r) async {
    final json = await _rpc<Map<String, dynamic>>('devotee_record_marriage', {
      'p_bride': r.brideId,
      'p_groom': r.groomId,
      'p_marriage_date': isoDate(r.marriageDate),
      'p_mover': r.brideMoves ? 'bride' : 'groom',
      'p_family_mode': r.familyMode.code,
      'p_family_id': r.familyId,
      'p_new_family_name': r.newFamilyName,
      'p_new_family_name_gu': r.newFamilyNameGu,
      'p_new_family_branch_id': r.newFamilyBranchId,
      'p_new_branch_id': r.newBranchId,
    });
    return json['family_id'] as String?;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
