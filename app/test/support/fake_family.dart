import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/family/family_models.dart';
import 'package:loya_bhagat/core/family/family_plan.dart';
import 'package:loya_bhagat/core/family/family_repository.dart';

import 'fake_devotees.dart';

/// In-memory FamilyRepository. People are added with [person]; families,
/// memberships and relationships are kept as the server would, without the
/// derived relations (set [derived] to show some).
class FakeFamilyRepository implements FamilyRepository {
  FakeFamilyRepository() {
    void t(String code, String en, String? g, String kind) => types.add(
      RelationshipType(
        id: code,
        code: code,
        labelEn: en,
        fromGender: g,
        kind: kind,
        sortOrder: types.length + 1,
        isActive: true,
        isSystem: true,
      ),
    );
    t('father', 'Father', 'male', 'parent');
    t('mother', 'Mother', 'female', 'parent');
    t('husband', 'Husband', 'male', 'spouse');
    t('wife', 'Wife', 'female', 'spouse');
    t('son', 'Son', 'male', 'child');
    t('daughter', 'Daughter', 'female', 'child');
    t('brother', 'Brother', 'male', 'sibling');
    t('sister', 'Sister', 'female', 'sibling');
  }

  final calls = <String>[];
  final types = <RelationshipType>[];
  final people = <String, FamilyPerson>{};
  final _families = <String, _Family>{};
  final memberships = <_Membership>[];
  final relationships = <_Rel>[];
  final derived = <String, List<DerivedLink>>{};
  MarriageRequest? lastMarriage;
  FamilyPlan? lastPlan;

  /// Where [createDevoteeWithFamily] saves people.
  FakeDevoteeRepository? devotees;

  bool canManage = false;

  /// Devotees whose family part the user may not see.
  final denied = <String>{};
  AppException? failWith;
  int _next = 1;

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  void person(
    String id,
    String name, {
    String gender = 'male',
    bool inScope = true,
    String lifeStatus = 'alive',
    String? branch = 'Ahmedabad Central',
    String? address,
    String? previousAddress,
  }) => people[id] = FamilyPerson(
    id: id,
    code: 'LB-${id.padLeft(6, '0')}',
    fullName: name,
    gender: gender,
    inScope: inScope,
    lifeStatus: lifeStatus,
    branchName: branch,
    currentAddress: address == null || !inScope
        ? null
        : PersonAddress(fullAddress: address, place: 'Ahmedabad'),
    previousAddress: previousAddress == null || !inScope
        ? null
        : PersonAddress(fullAddress: previousAddress, place: 'Ahmedabad'),
  );

  String addFamily(
    String name, {
    String? id,
    String branchId = 'b1',
    String? headId,
    List<String> members = const [],
  }) {
    final fid = id ?? 'f${_next++}';
    _families[fid] = _Family(fid, name, branchId, headId);
    for (final m in members) {
      _addMember(fid, m, 'birth', primary: !_hasPrimary(m));
    }
    return fid;
  }

  /// "[from] is the [type] of [to]", with the reverse.
  void relate(String from, String type, String to) {
    relationships.add(_Rel('r${_next++}', from, type, to));
  }

  bool _hasPrimary(String devoteeId) =>
      memberships.any((m) => m.devoteeId == devoteeId && m.open && m.primary);

  _Membership _addMember(
    String familyId,
    String devoteeId,
    String type, {
    required bool primary,
  }) {
    if (primary) {
      for (final m in memberships.where((m) => m.devoteeId == devoteeId)) {
        m.primary = false;
      }
    }
    final m = _Membership(
      'm${_next++}',
      familyId,
      devoteeId,
      type,
      primary,
      DateTime(2020),
    );
    memberships.add(m);
    return m;
  }

  RelationshipType _type(String id) => types.firstWhere((t) => t.id == id);

  @override
  Future<List<RelationshipType>> relationshipTypes({
    bool includeInactive = false,
  }) async {
    await _record('types:$includeInactive');
    return [
      for (final t in types)
        if (includeInactive || t.isActive) t,
    ];
  }

  @override
  Future<String> createRelationshipType({
    required String labelEn,
    String? labelGu,
    String? fromGender,
    String? inverseMaleId,
    String? inverseFemaleId,
  }) async {
    await _record('createType:$labelEn:$inverseMaleId:$inverseFemaleId');
    final id = 'custom${_next++}';
    types.add(
      RelationshipType(
        id: id,
        code: id,
        labelEn: labelEn,
        labelGu: labelGu,
        fromGender: fromGender,
        inverseMaleId: inverseMaleId,
        inverseFemaleId: inverseFemaleId,
        kind: 'other',
        sortOrder: types.length + 1,
        isActive: true,
        isSystem: false,
      ),
    );
    return id;
  }

  @override
  Future<void> updateRelationshipType(
    String id, {
    required String labelEn,
    String? labelGu,
    String? fromGender,
    String? inverseMaleId,
    String? inverseFemaleId,
    required bool isActive,
  }) async {
    await _record('updateType:$id:$labelEn:$inverseMaleId:$inverseFemaleId');
    final i = types.indexWhere((t) => t.id == id);
    final t = types[i];
    types[i] = RelationshipType(
      id: id,
      code: t.code,
      labelEn: labelEn,
      labelGu: labelGu,
      fromGender: fromGender,
      inverseMaleId: inverseMaleId,
      inverseFemaleId: inverseFemaleId,
      kind: t.kind,
      sortOrder: t.sortOrder,
      isActive: isActive,
      isSystem: t.isSystem,
    );
  }

  Membership _membershipView(_Membership m) {
    final f = _families[m.familyId]!;
    return Membership(
      membershipId: m.id,
      familyId: f.id,
      familyCode: f.code,
      familyName: f.name,
      membershipType: m.type,
      isPrimary: m.primary,
      inScope: true,
      branchName: 'Ahmedabad Central',
      validFrom: m.from,
      validTo: m.to,
      endReason: m.endReason,
    );
  }

  RelationshipLink _link(_Rel r) {
    final t = _type(r.type);
    return RelationshipLink(
      relationshipId: r.id,
      code: t.code,
      kind: t.kind,
      labelEn: t.labelEn,
      person: people[r.from]!,
      validTo: r.to == null ? null : DateTime(2026, 12, 17),
      endKind: r.endKind,
      endReason: r.endReason,
    );
  }

  @override
  Future<DevoteeFamily> devoteeFamily(String devoteeId) async {
    await _record('devoteeFamily:$devoteeId');
    if (denied.contains(devoteeId)) {
      throw const AppException('permission denied', code: '42501');
    }
    final mine = [
      for (final m in memberships)
        if (m.devoteeId == devoteeId) _membershipView(m),
    ];
    final rels = [
      for (final r in relationships)
        if (r.toId == devoteeId) r,
    ];
    return DevoteeFamily(
      memberships: mine,
      relationships: [
        for (final r in rels)
          if (r.to == null) _link(r),
      ],
      derived: derived[devoteeId] ?? const [],
      history: [
        for (final r in rels)
          if (r.to != null) _link(r),
      ],
      canManage: canManage,
    );
  }

  @override
  Future<void> addRelationship({
    required String fromId,
    required String typeId,
    required String toId,
    DateTime? validFrom,
  }) async {
    await _record('addRelationship:$fromId:$typeId:$toId');
    relate(fromId, typeId, toId);
  }

  @override
  Future<void> endRelationship(
    String relationshipId, {
    required String kind,
    required String reason,
    DateTime? on,
  }) async {
    await _record('endRelationship:$relationshipId:$kind:$reason');
    final r = relationships.firstWhere((r) => r.id == relationshipId);
    r
      ..to = 'ended'
      ..endKind = kind
      ..endReason = reason;
  }

  @override
  Future<FamilyPage> families({
    String? query,
    String? branchId,
    int limit = 50,
    int offset = 0,
  }) async {
    await _record('families:${query ?? ''}:${branchId ?? ''}');
    final q = (query ?? '').toLowerCase();
    final hits = [
      for (final f in _families.values)
        if ((branchId == null || f.branchId == branchId) &&
            (q.isEmpty ||
                f.name.toLowerCase().contains(q) ||
                f.code.toLowerCase() == q))
          FamilySummary(
            id: f.id,
            code: f.code,
            name: f.name,
            branchId: f.branchId,
            branchName: 'Ahmedabad Central',
            memberCount: memberships
                .where((m) => m.familyId == f.id && m.open)
                .length,
            headName: f.headId == null ? null : people[f.headId]?.fullName,
          ),
    ];
    return FamilyPage(
      items: hits.skip(offset).take(limit).toList(),
      total: hits.length,
    );
  }

  Relation? _relation(String other, String? to) {
    if (to == null) return null;
    if (other == to) return const Relation(code: 'self');
    final r = relationships
        .where((r) => r.from == other && r.toId == to && r.to == null)
        .firstOrNull;
    if (r == null) return null;
    final t = _type(r.type);
    return Relation(code: t.code, labelEn: t.labelEn);
  }

  @override
  Future<FamilyDetail> family(String familyId, {String? forDevoteeId}) async {
    await _record('family:$familyId:${forDevoteeId ?? ''}');
    final f = _families[familyId];
    if (f == null) {
      throw const AppException('family not found', code: 'P0002');
    }
    final forId = forDevoteeId ?? f.headId;
    FamilyMember member(_Membership m) => FamilyMember(
      membershipId: m.id,
      membershipType: m.type,
      isPrimary: m.primary,
      validFrom: m.from,
      validTo: m.to,
      endReason: m.endReason,
      person: people[m.devoteeId]!,
      relation: m.open ? _relation(m.devoteeId, forId) : null,
    );
    return FamilyDetail(
      id: f.id,
      code: f.code,
      name: f.name,
      branchId: f.branchId,
      branchName: 'Ahmedabad Central',
      headDevoteeId: f.headId,
      forDevoteeId: forId,
      canManage: canManage,
      members: [
        for (final m in memberships)
          if (m.familyId == familyId && m.open) member(m),
      ],
      history: [
        for (final m in memberships)
          if (m.familyId == familyId && !m.open) member(m),
      ],
    );
  }

  @override
  Future<String> createFamily({
    required String name,
    String? nameGu,
    required String branchId,
    String? notes,
  }) async {
    await _record('createFamily:$name:$branchId');
    return addFamily(name, branchId: branchId);
  }

  @override
  Future<void> updateFamily(
    String familyId, {
    required String name,
    String? nameGu,
    required String branchId,
    String? headDevoteeId,
    String? notes,
  }) async {
    await _record('updateFamily:$familyId:$name:${headDevoteeId ?? ''}');
    final f = _families[familyId]!;
    _families[familyId] = _Family(f.id, name, branchId, headDevoteeId);
  }

  @override
  Future<void> addMember(
    String familyId,
    String devoteeId, {
    required String membershipType,
    DateTime? from,
    String? reason,
    bool? makePrimary,
  }) async {
    await _record('addMember:$familyId:$devoteeId:$membershipType');
    _addMember(
      familyId,
      devoteeId,
      membershipType,
      primary: makePrimary ?? !_hasPrimary(devoteeId),
    );
  }

  @override
  Future<void> endMembership(
    String membershipId, {
    required String reason,
    DateTime? on,
  }) async {
    await _record('endMembership:$membershipId:$reason');
    final m = memberships.firstWhere((m) => m.id == membershipId);
    m
      ..to = DateTime(2026, 12, 17)
      ..endReason = reason
      ..primary = false;
    final f = _families[m.familyId]!;
    if (f.headId == m.devoteeId) {
      _families[f.id] = _Family(f.id, f.name, f.branchId, null);
    }
  }

  @override
  Future<void> setPrimary(String membershipId) async {
    await _record('setPrimary:$membershipId');
    final m = memberships.firstWhere((m) => m.id == membershipId);
    for (final o in memberships.where((o) => o.devoteeId == m.devoteeId)) {
      o.primary = o.id == m.id;
    }
  }

  @override
  Future<String> createDevoteeWithFamily(
    DevoteeDraft draft,
    FamilyPlan plan,
  ) async {
    await _record('createWithFamily:${plan.familyId ?? plan.newFamilyName}');
    lastPlan = plan;
    Future<String> save(DevoteeDraft d) async {
      final id = await devotees!.create(d);
      person(id, '${d.firstName} ${d.surname}', gender: d.gender!);
      return id;
    }

    final relatives = [
      for (final r in plan.relatives)
        (
          r,
          r.existing?.id ??
              await save(
                DevoteeDraft(
                  firstName: r.person!.firstName,
                  surname: r.person!.surname,
                  gender: r.gender,
                  branchId: draft.branchId,
                ),
              ),
        ),
    ];
    final id = await save(draft);
    final family =
        plan.familyId ??
        addFamily(plan.newFamilyName!, branchId: draft.branchId!, headId: id);
    _addMember(family, id, plan.membershipType ?? 'birth', primary: true);
    for (final (r, rid) in relatives) {
      relate(rid, r.type.id, id);
      if (!memberships.any((m) => m.devoteeId == rid && m.open)) {
        _addMember(family, rid, 'birth', primary: true);
      }
    }
    return id;
  }

  @override
  Future<String?> recordMarriage(MarriageRequest request) async {
    await _record(
      'marriage:${request.brideId}:${request.groomId}:'
      '${request.brideMoves ? 'bride' : 'groom'}:${request.familyMode.code}:'
      '${request.familyId ?? ''}:${request.newBranchId ?? ''}',
    );
    lastMarriage = request;
    relate(request.groomId, 'husband', request.brideId);
    relate(request.brideId, 'wife', request.groomId);
    if (request.familyMode == MarriageFamilyMode.join) {
      _addMember(request.familyId!, request.moverId, 'marriage', primary: true);
      return request.familyId;
    }
    return null;
  }
}

class _Family {
  _Family(this.id, this.name, this.branchId, this.headId);

  final String id;
  final String name;
  final String branchId;
  final String? headId;

  String get code =>
      'FAM-${id.replaceAll(RegExp('[^0-9]'), '').padLeft(5, '0')}';
}

class _Membership {
  _Membership(
    this.id,
    this.familyId,
    this.devoteeId,
    this.type,
    this.primary,
    this.from,
  );

  final String id;
  final String familyId;
  final String devoteeId;
  final String type;
  bool primary;
  final DateTime from;
  DateTime? to;
  String? endReason;

  bool get open => to == null;
}

class _Rel {
  _Rel(this.id, this.from, this.type, this.toId);

  final String id;
  final String from;
  final String type;
  final String toId;

  /// Non-null once ended.
  String? to;
  String? endKind;
  String? endReason;
}
