import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/geo/geo_models.dart';
import 'package:loya_bhagat/core/geo/geo_repository.dart';

/// In-memory GeoRepository with a small tree:
/// India > Gujarat > Ahmedabad, Surat; India > Maharashtra.
class FakeGeoRepository implements GeoRepository {
  FakeGeoRepository() {
    _add('in', null, GeoLevel.country, 'India', 'ભારત');
    _add('gj', 'in', GeoLevel.state, 'Gujarat', 'ગુજરાત');
    _add('mh', 'in', GeoLevel.state, 'Maharashtra', null);
    _add('amd', 'gj', GeoLevel.district, 'Ahmedabad', 'અમદાવાદ');
    _add('srt', 'gj', GeoLevel.district, 'Surat', null);
  }

  final units = <String, GeoUnit>{};
  final branchList = <Branch>[];
  final history = <String, List<BranchCoverage>>{};
  final scopes = <String, List<UserScope>>{};
  final calls = <String>[];
  AppException? failWith;

  void _add(
    String id,
    String? parent,
    GeoLevel level,
    String name,
    String? gu,
  ) => units[id] = GeoUnit(
    id: id,
    parentId: parent,
    level: level,
    name: name,
    nameGu: gu,
  );

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  String _fullName(String id) {
    final parts = <String>[];
    String? at = id;
    while (at != null) {
      parts.add(units[at]!.name);
      at = units[at]!.parentId;
    }
    return parts.join(', ');
  }

  @override
  Future<List<GeoUnit>> children(
    String? parentId, {
    bool includeInactive = false,
  }) async => [
    for (final u in units.values)
      if (u.parentId == parentId && (includeInactive || u.isActive))
        GeoUnit(
          id: u.id,
          parentId: u.parentId,
          level: u.level,
          name: u.name,
          nameGu: u.nameGu,
          postalCodes: u.postalCodes,
          isActive: u.isActive,
          childCount: units.values.where((c) => c.parentId == u.id).length,
        ),
  ]..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<List<GeoHit>> search(String query, {GeoLevel? level}) async => [
    for (final u in units.values)
      if (u.isActive && u.name.toLowerCase().contains(query.toLowerCase()))
        GeoHit(
          id: u.id,
          level: u.level,
          name: u.name,
          fullName: _fullName(u.id),
        ),
  ];

  @override
  Future<List<GeoCrumb>> ancestors(String id) async {
    final out = <GeoCrumb>[];
    String? at = id;
    while (at != null) {
      final u = units[at]!;
      out.insert(
        0,
        GeoCrumb(id: u.id, level: u.level, name: u.name, nameGu: u.nameGu),
      );
      at = u.parentId;
    }
    return out;
  }

  @override
  Future<String> createUnit({
    required String? parentId,
    required GeoLevel level,
    required String name,
    String? nameGu,
    List<String> postalCodes = const [],
  }) async {
    await _record(
      'create:$parentId:${level.name}:$name:${nameGu ?? ''}:${postalCodes.join(',')}',
    );
    final id = 'new${units.length}';
    _add(id, parentId, level, name, nameGu);
    return id;
  }

  @override
  Future<void> updateUnit({
    required String id,
    required String name,
    String? nameGu,
    required List<String> postalCodes,
    required bool isActive,
  }) async {
    await _record('update:$id:$name:$isActive');
    final u = units[id]!;
    units[id] = GeoUnit(
      id: id,
      parentId: u.parentId,
      level: u.level,
      name: name,
      nameGu: nameGu,
      postalCodes: postalCodes,
      isActive: isActive,
    );
  }

  @override
  Future<void> moveUnit(String id, String newParentId) async {
    await _record('move:$id:$newParentId');
    final u = units[id]!;
    units[id] = GeoUnit(
      id: id,
      parentId: newParentId,
      level: u.level,
      name: u.name,
      nameGu: u.nameGu,
    );
  }

  @override
  Future<List<Branch>> branches({bool includeInactive = false}) async => [
    for (final b in branchList)
      if (includeInactive || b.isActive) b,
  ];

  @override
  Future<List<BranchCoverage>> coverageHistory(String branchId) async =>
      history[branchId] ?? const [];

  @override
  Future<String> createBranch({
    required String code,
    required String name,
    String? nameGu,
  }) async {
    await _record('createBranch:$code:$name');
    final id = 'b${branchList.length + 1}';
    branchList.add(Branch(id: id, code: code, name: name, nameGu: nameGu));
    return id;
  }

  @override
  Future<void> updateBranch({
    required String id,
    required String name,
    String? nameGu,
    required bool isActive,
  }) => _record('updateBranch:$id:$name:$isActive');

  @override
  Future<void> addCoverage(
    String branchId,
    String geoUnitId, {
    DateTime? from,
  }) => _record('addCoverage:$branchId:$geoUnitId');

  @override
  Future<void> endCoverage(String coverageId, {DateTime? on}) =>
      _record('endCoverage:$coverageId');

  @override
  Future<List<UserScope>> userScopes(String userId) async =>
      scopes[userId] ?? const [];

  @override
  Future<void> setUserScopes(
    String userId, {
    required List<String> geoUnitIds,
    required List<String> branchIds,
  }) =>
      _record('scopes:$userId:${geoUnitIds.join(',')}:${branchIds.join(',')}');
}

BranchCoverage coverage(String id, String geoId, String name, {DateTime? to}) =>
    BranchCoverage(
      coverageId: id,
      geoUnitId: geoId,
      fullName: name,
      validFrom: DateTime(2026, 1, 1),
      validTo: to,
    );
