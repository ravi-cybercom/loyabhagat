import 'geo_models.dart';

/// Geography, branches and staff areas. The database checks every call:
/// reading needs an active account, changes need geography.manage,
/// branch.manage or user.manage.
abstract interface class GeoRepository {
  Future<List<GeoUnit>> children(String? parentId, {bool includeInactive});

  Future<List<GeoHit>> search(String query, {GeoLevel? level});

  /// The place and its ancestors, top first.
  Future<List<GeoCrumb>> ancestors(String id);

  Future<String> createUnit({
    required String? parentId,
    required GeoLevel level,
    required String name,
    String? nameGu,
    List<String> postalCodes,
  });

  Future<void> updateUnit({
    required String id,
    required String name,
    String? nameGu,
    required List<String> postalCodes,
    required bool isActive,
  });

  Future<void> moveUnit(String id, String newParentId);

  Future<List<Branch>> branches({bool includeInactive});

  /// Every coverage row of a branch, current and ended.
  Future<List<BranchCoverage>> coverageHistory(String branchId);

  Future<String> createBranch({
    required String code,
    required String name,
    String? nameGu,
  });

  Future<void> updateBranch({
    required String id,
    required String name,
    String? nameGu,
    required bool isActive,
  });

  Future<void> addCoverage(String branchId, String geoUnitId, {DateTime? from});

  Future<void> endCoverage(String coverageId, {DateTime? on});

  Future<List<UserScope>> userScopes(String userId);

  Future<void> setUserScopes(
    String userId, {
    required List<String> geoUnitIds,
    required List<String> branchIds,
  });
}
