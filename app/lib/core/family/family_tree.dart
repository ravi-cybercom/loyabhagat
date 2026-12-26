// A whole family around one devotee: the people, how they are linked, and
// what is still missing from their records.

import '../geo/geo_models.dart' show localName;
import 'family_models.dart';

/// A detail that can be missing from a record, as the server names it.
enum MissingDetail {
  dateOfBirth('date_of_birth'),
  mobile('mobile'),
  address('address'),
  father('father'),
  mother('mother');

  const MissingDetail(this.code);

  final String code;

  /// Father and mother: someone to add, not a field to fill in. The oldest
  /// people in every tree lack them, so they do not count as incomplete.
  bool get isParent => this == father || this == mother;
}

class TreePerson {
  const TreePerson({
    required this.person,
    this.age,
    this.missing,
    this.hasMore = false,
  });

  factory TreePerson.fromJson(Map<String, dynamic> j) => TreePerson(
    person: FamilyPerson.fromJson(j),
    age: (j['age'] as num?)?.toInt(),
    missing: j['missing'] == null
        ? null
        : {
            for (final code in j['missing'] as List)
              ...MissingDetail.values.where((m) => m.code == code),
          },
    hasMore: j['has_more'] as bool? ?? false,
  );

  final FamilyPerson person;
  final int? age;

  /// Null when the user may not know (someone outside their areas).
  final Set<MissingDetail>? missing;

  /// They have relatives that this tree does not reach.
  final bool hasMore;

  String get id => person.id;

  List<MissingDetail> get missingDetails => [
    for (final m in MissingDetail.values)
      if (!m.isParent && (missing?.contains(m) ?? false)) m,
  ];
}

/// "[from] is the [type] of [to]". The server sends both directions.
class TreeLink {
  const TreeLink(this.from, this.type, this.to);

  final String from;
  final TreeRelation type;
  final String to;
}

/// The name of a relationship, and what kind it is.
class TreeRelation {
  const TreeRelation({
    required this.code,
    required this.kind,
    required this.labelEn,
    this.labelGu,
  });

  factory TreeRelation.fromJson(Map<String, dynamic> j) => TreeRelation(
    code: j['code'] as String,
    kind: j['kind'] as String? ?? 'other',
    labelEn: j['label_en'] as String,
    labelGu: j['label_gu'] as String?,
  );

  final String code;
  final String kind;
  final String labelEn;
  final String? labelGu;

  String label(String lang) => localName(labelEn, labelGu, lang);
}

/// One step from a devotee towards a relative: [person] is the [relation] of
/// whoever came before.
class TreeStep {
  const TreeStep(this.relation, this.person);

  final TreeRelation relation;
  final TreePerson person;
}

class FamilyTree {
  FamilyTree({
    required this.rootId,
    required this.people,
    required this.links,
    required List<TreeRelation> relations,
    this.canManage = false,
  }) : _byId = {for (final p in people) p.id: p},
       _relations = {for (final r in relations) r.code: r};

  factory FamilyTree.fromJson(Map<String, dynamic> j) {
    final relations = [
      for (final t in j['types'] as List? ?? const [])
        TreeRelation.fromJson(t as Map<String, dynamic>),
    ];
    final byCode = {for (final r in relations) r.code: r};
    return FamilyTree(
      rootId: j['root_id'] as String,
      people: [
        for (final p in j['people'] as List? ?? const [])
          TreePerson.fromJson(p as Map<String, dynamic>),
      ],
      links: [
        for (final l
            in (j['links'] as List? ?? const []).cast<Map<String, dynamic>>())
          if (byCode[l['type']] case final type?)
            TreeLink(l['from'] as String, type, l['to'] as String),
      ],
      relations: relations,
      canManage: j['can_manage'] as bool? ?? false,
    );
  }

  final String rootId;
  final List<TreePerson> people;
  final List<TreeLink> links;
  final bool canManage;
  final Map<String, TreePerson> _byId;
  final Map<String, TreeRelation> _relations;

  TreePerson? operator [](String id) => _byId[id];

  TreePerson get root => _byId[rootId]!;

  TreeRelation? relation(String code) => _relations[code];

  /// People whose own details are not all filled in.
  List<TreePerson> get incomplete => [
    for (final p in people)
      if (p.missingDetails.isNotEmpty) p,
  ];

  /// Someone in this tree has relatives outside it.
  bool get isCut => people.any((p) => p.hasMore);

  /// The shortest way from the root to every person, by blood first.
  late final Map<String, List<TreeStep>> _paths = () {
    const kinds = ['parent', 'child', 'sibling', 'spouse'];
    int rank(TreeLink l) {
      final i = kinds.indexOf(l.type.kind);
      return i < 0 ? kinds.length : i;
    }

    final next = <String, List<TreeLink>>{};
    for (final l in links) {
      next.putIfAbsent(l.to, () => []).add(l);
    }
    for (final list in next.values) {
      list.sort((a, b) => rank(a).compareTo(rank(b)));
    }
    final paths = <String, List<TreeStep>>{rootId: const []};
    final queue = [rootId];
    for (var i = 0; i < queue.length; i++) {
      for (final l in next[queue[i]] ?? const <TreeLink>[]) {
        final person = _byId[l.from];
        if (person == null || paths.containsKey(l.from)) continue;
        paths[l.from] = [...paths[queue[i]]!, TreeStep(l.type, person)];
        queue.add(l.from);
      }
    }
    return paths;
  }();

  /// Each person on the way from the root to [id], ending with [id].
  List<TreeStep> pathTo(String id) => _paths[id] ?? const [];

  /// How [id] is related to the root, in as few words as possible: a
  /// father's father's son is a "father's brother", so [Father, Brother].
  /// Empty for the root.
  List<TreeRelation> relationTo(String id) {
    final steps = [for (final s in pathTo(id)) (s.relation, s.person)];
    void merge(Map<(String, String), (String, String)> pairs) {
      for (var i = 0; i + 1 < steps.length;) {
        final (a, _) = steps[i];
        final (b, person) = steps[i + 1];
        final to = pairs[(a.kind, b.kind)];
        final short = to == null
            ? null
            : relation(person.person.gender == 'male' ? to.$1 : to.$2);
        if (short == null) {
          i++;
        } else {
          steps.replaceRange(i, i + 2, [(short, person)]);
        }
      }
    }

    // Brothers and sisters first, or an uncle becomes a grandfather's son.
    merge(const {('parent', 'child'): ('brother', 'sister')});
    merge(const {
      ('parent', 'parent'): ('grandfather', 'grandmother'),
      ('child', 'child'): ('grandson', 'granddaughter'),
      ('spouse', 'parent'): ('father_in_law', 'mother_in_law'),
      ('child', 'spouse'): ('son_in_law', 'daughter_in_law'),
    });
    return [for (final (r, _) in steps) r];
  }

  /// The parents not recorded for the root, as the codes to add them with.
  List<String> get rootMissingParents => [
    for (final m in const [MissingDetail.father, MissingDetail.mother])
      if (root.missing?.contains(m) ?? false) m.code,
  ];
}
