import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/family/family_models.dart';
import 'package:loya_bhagat/core/family/relative_draft.dart';
import 'package:loya_bhagat/core/family/family_repository.dart';

import 'fake_devotees.dart';

/// In-memory FamilyRepository. People are added with [person]; relationships
/// are kept as the server would, without the derived relations (set [derived]
/// to show some).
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
  final relationships = <_Rel>[];
  final derived = <String, List<DerivedLink>>{};
  MarriageRequest? lastMarriage;
  List<RelativeDraft>? lastRelatives;
  bool? lastLinkTogether;

  /// Where [createDevoteeWithRelatives] saves people.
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
  }) => people[id] = FamilyPerson(
    id: id,
    code: 'LB-${id.padLeft(6, '0')}',
    fullName: name,
    gender: gender,
    inScope: inScope,
    lifeStatus: lifeStatus,
    branchName: branch,
  );

  /// "[from] is the [type] of [to]", with the reverse.
  void relate(String from, String type, String to) {
    relationships.add(_Rel('r${_next++}', from, type, to));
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
    final rels = [
      for (final r in relationships)
        if (r.toId == devoteeId) r,
    ];
    return DevoteeFamily(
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
  Future<String> createDevoteeWithRelatives(
    DevoteeDraft draft,
    List<RelativeDraft> relatives, {
    required bool linkTogether,
  }) async {
    await _record('createWithRelatives:${relatives.length}');
    lastRelatives = List.of(relatives);
    lastLinkTogether = linkTogether;
    Future<String> save(DevoteeDraft d) async {
      final id = await devotees!.create(d);
      person(id, '${d.firstName} ${d.surname}', gender: d.gender!);
      return id;
    }

    final links = [
      for (final r in relatives)
        (
          r.type.id,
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
    for (final (type, relative) in links) {
      relate(relative, type, id);
    }
    return id;
  }

  @override
  Future<void> recordMarriage(MarriageRequest request) async {
    await _record(
      'marriage:${request.brideId}:${request.groomId}:'
      '${request.brideMoves ? 'bride' : 'groom'}:${request.newBranchId ?? ''}',
    );
    lastMarriage = request;
    relate(request.groomId, 'husband', request.brideId);
    relate(request.brideId, 'wife', request.groomId);
  }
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
