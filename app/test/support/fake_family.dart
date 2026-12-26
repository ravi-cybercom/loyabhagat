import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/family/family_models.dart';
import 'package:loya_bhagat/core/family/family_tree.dart';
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
        inverseMaleId: _inverse[code]?.$1,
        inverseFemaleId: _inverse[code]?.$2,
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

  static const _inverse = {
    'father': ('son', 'daughter'),
    'mother': ('son', 'daughter'),
    'husband': (null, 'wife'),
    'wife': ('husband', null),
    'son': ('father', 'mother'),
    'daughter': ('father', 'mother'),
    'brother': ('brother', 'sister'),
    'sister': ('brother', 'sister'),
  };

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

  /// What is missing from each person's record in the tree; nothing when not
  /// given.
  final missing = <String, Set<MissingDetail>>{};

  /// Whose tree [myFamilyTree] shows.
  String? me;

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

  /// Everyone linked to [rootId], as the server walks them.
  FamilyTree treeOf(String rootId) {
    final links = <TreeLink>[];
    TreeRelation relation(RelationshipType t) =>
        TreeRelation(code: t.code, kind: t.kind, labelEn: t.labelEn);
    for (final r in relationships.where((r) => r.to == null)) {
      final t = _type(r.type);
      links.add(TreeLink(r.from, relation(t), r.toId));
      final back = people[r.toId]!.gender == 'male'
          ? t.inverseMaleId
          : t.inverseFemaleId;
      if (back != null) {
        links.add(TreeLink(r.toId, relation(_type(back)), r.from));
      }
    }
    final ids = [rootId];
    for (var i = 0; i < ids.length; i++) {
      for (final l in links) {
        if (l.to == ids[i] && !ids.contains(l.from)) ids.add(l.from);
      }
    }
    return FamilyTree(
      rootId: rootId,
      people: [
        for (final id in ids)
          TreePerson(
            person: people[id]!,
            missing: people[id]!.inScope ? missing[id] ?? const {} : null,
          ),
      ],
      links: [
        for (final l in links)
          if (ids.contains(l.from)) l,
      ],
      relations: [
        for (final t in types) relation(t),
        for (final (code, en) in const [
          ('grandfather', 'Grandfather'),
          ('grandmother', 'Grandmother'),
          ('grandson', 'Grandson'),
          ('granddaughter', 'Granddaughter'),
          ('father_in_law', 'Father-in-law'),
          ('mother_in_law', 'Mother-in-law'),
          ('son_in_law', 'Son-in-law'),
          ('daughter_in_law', 'Daughter-in-law'),
        ])
          TreeRelation(code: code, kind: code, labelEn: en),
      ],
      canManage: canManage,
    );
  }

  @override
  Future<FamilyTree> familyTree(String devoteeId) async {
    await _record('familyTree:$devoteeId');
    if (denied.contains(devoteeId)) {
      throw const AppException('devotee not found', code: 'P0002');
    }
    return treeOf(devoteeId);
  }

  @override
  Future<FamilyTree> myFamilyTree() async {
    await _record('myFamilyTree');
    return treeOf(me!);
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
