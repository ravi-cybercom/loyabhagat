import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'geo_models.dart';
import 'geo_repository.dart';

class SupabaseGeoRepository implements GeoRepository {
  SupabaseGeoRepository(this._client);

  final SupabaseClient _client;

  Future<List<T>> _list<T>(
    String fn,
    Map<String, dynamic> params,
    T Function(Map<String, dynamic>) parse,
  ) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(fn, params: params);
    return [for (final r in rows) parse(Map<String, dynamic>.from(r as Map))];
  });

  @override
  Future<List<GeoUnit>> children(
    String? parentId, {
    bool includeInactive = false,
  }) => _list('geo_children', {
    'p_parent_id': parentId,
    'p_include_inactive': includeInactive,
  }, GeoUnit.fromJson);

  @override
  Future<List<GeoHit>> search(String query, {GeoLevel? level}) => _list(
    'geo_search',
    {'p_query': query, 'p_level': level?.name},
    GeoHit.fromJson,
  );

  @override
  Future<List<GeoCrumb>> ancestors(String id) =>
      _list('geo_ancestors', {'p_geo_unit_id': id}, GeoCrumb.fromJson);

  @override
  Future<String> createUnit({
    required String? parentId,
    required GeoLevel level,
    required String name,
    String? nameGu,
    List<String> postalCodes = const [],
  }) => _guard(
    () => _client.rpc<String>(
      'admin_geo_create',
      params: {
        'p_parent_id': parentId,
        'p_level': level.name,
        'p_name': name,
        'p_name_gu': nameGu,
        'p_postal_codes': postalCodes,
      },
    ),
  );

  @override
  Future<void> updateUnit({
    required String id,
    required String name,
    String? nameGu,
    required List<String> postalCodes,
    required bool isActive,
  }) => _guard(
    () => _client.rpc<void>(
      'admin_geo_update',
      params: {
        'p_id': id,
        'p_name': name,
        'p_name_gu': nameGu,
        'p_postal_codes': postalCodes,
        'p_is_active': isActive,
      },
    ),
  );

  @override
  Future<void> moveUnit(String id, String newParentId) => _guard(
    () => _client.rpc<void>(
      'admin_geo_move',
      params: {'p_id': id, 'p_new_parent_id': newParentId},
    ),
  );

  @override
  Future<List<Branch>> branches({bool includeInactive = false}) => _list(
    'branch_list',
    {'p_include_inactive': includeInactive},
    Branch.fromJson,
  );

  @override
  Future<List<BranchCoverage>> coverageHistory(String branchId) => _list(
    'branch_coverage_history',
    {'p_branch_id': branchId},
    BranchCoverage.fromJson,
  );

  @override
  Future<String> createBranch({
    required String code,
    required String name,
    String? nameGu,
  }) => _guard(
    () => _client.rpc<String>(
      'admin_branch_create',
      params: {'p_code': code, 'p_name': name, 'p_name_gu': nameGu},
    ),
  );

  @override
  Future<void> updateBranch({
    required String id,
    required String name,
    String? nameGu,
    required bool isActive,
  }) => _guard(
    () => _client.rpc<void>(
      'admin_branch_update',
      params: {
        'p_id': id,
        'p_name': name,
        'p_name_gu': nameGu,
        'p_is_active': isActive,
      },
    ),
  );

  @override
  Future<void> addCoverage(
    String branchId,
    String geoUnitId, {
    DateTime? from,
  }) => _guard(
    () => _client.rpc<String>(
      'admin_branch_add_coverage',
      params: {
        'p_branch_id': branchId,
        'p_geo_unit_id': geoUnitId,
        'p_valid_from': _date(from),
      },
    ),
  );

  @override
  Future<void> endCoverage(String coverageId, {DateTime? on}) => _guard(
    () => _client.rpc<void>(
      'admin_branch_end_coverage',
      params: {'p_coverage_id': coverageId, 'p_valid_to': _date(on)},
    ),
  );

  @override
  Future<List<UserScope>> userScopes(String userId) => _list(
    'admin_list_user_scopes',
    {'p_user_id': userId},
    UserScope.fromJson,
  );

  @override
  Future<void> setUserScopes(
    String userId, {
    required List<String> geoUnitIds,
    required List<String> branchIds,
  }) => _guard(
    () => _client.rpc<void>(
      'admin_set_user_scopes',
      params: {
        'p_user_id': userId,
        'p_geo_unit_ids': geoUnitIds,
        'p_branch_ids': branchIds,
      },
    ),
  );

  static String? _date(DateTime? d) => d?.toIso8601String().substring(0, 10);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
