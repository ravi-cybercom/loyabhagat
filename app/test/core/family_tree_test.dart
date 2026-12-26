import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/family/family_tree.dart';
import 'package:loya_bhagat/core/family/tree_layout.dart';

import '../support/fake_family.dart';
import '../support/sample_family.dart';

String relation(FamilyTree tree, String id) =>
    tree.relationTo(id).map((r) => r.labelEn).join(' > ');

void expectNoOverlap(TreeLayout layout) {
  final cards = layout.cards.values.toList();
  for (var i = 0; i < cards.length; i++) {
    expect(
      (Offset.zero & layout.size).expandToInclude(cards[i]).size,
      layout.size,
      reason: 'a card is outside the canvas',
    );
    for (var j = i + 1; j < cards.length; j++) {
      expect(cards[i].overlaps(cards[j]), isFalse, reason: 'cards $i and $j');
    }
  }
}

void main() {
  group('Tree from the server', () {
    test('reads people, links and what is missing', () {
      final tree = FamilyTree.fromJson({
        'root_id': 'a',
        'can_manage': true,
        'people': [
          {
            'id': 'a',
            'full_name': 'Kiran Patel',
            'gender': 'male',
            'in_scope': true,
            'age': 30,
            'missing': ['mobile', 'father', 'something_new'],
            'has_more': false,
          },
          {
            'id': 'b',
            'full_name': 'Kokila Patel',
            'gender': 'female',
            'in_scope': false,
            'has_more': true,
          },
        ],
        'links': [
          {'from': 'b', 'to': 'a', 'type': 'mother'},
          {'from': 'a', 'to': 'b', 'type': 'son'},
        ],
        'types': [
          {'code': 'mother', 'kind': 'parent', 'label_en': 'Mother'},
          {'code': 'son', 'kind': 'child', 'label_en': 'Son'},
        ],
      });
      expect(tree.root.age, 30);
      expect(tree.root.missingDetails, [MissingDetail.mobile]);
      expect(tree.rootMissingParents, ['father']);
      expect(tree['b']!.missing, isNull);
      expect(tree.incomplete.map((p) => p.id), ['a']);
      expect(tree.isCut, isTrue);
      expect(tree.canManage, isTrue);
      expect(relation(tree, 'b'), 'Mother');
    });
  });

  group('How two people are related', () {
    final tree = sampleFamily().treeOf('kiran');
    for (final (id, expected) in const [
      ('kiran', ''),
      ('father', 'Father'),
      ('gf', 'Grandfather'),
      ('gm', 'Grandmother'),
      ('sister', 'Sister'),
      ('sisterh', 'Sister > Husband'),
      ('niece', 'Sister > Daughter'),
      ('uncle', 'Father > Brother'),
      ('aunt', 'Father > Brother > Wife'),
      ('cousin', 'Father > Brother > Son'),
      ('mgf', 'Grandfather'),
      ('wife', 'Wife'),
      ('wfather', 'Father-in-law'),
      ('wmother', 'Mother-in-law'),
      ('wbrother', 'Wife > Brother'),
      ('daughter', 'Daughter'),
    ]) {
      test('$id is "$expected"', () => expect(relation(tree, id), expected));
    }

    test('and from another side', () {
      final gf = sampleFamily().treeOf('gf');
      expect(relation(gf, 'mother'), 'Daughter-in-law');
      expect(relation(gf, 'kiran'), 'Grandson');
      expect(relation(gf, 'son'), 'Grandson > Son');
    });

    test('the way there names each person', () {
      expect(tree.pathTo('uncle').map((s) => s.person.id).last, 'uncle');
      expect(tree.pathTo('uncle'), hasLength(3));
      expect(tree.pathTo('kiran'), isEmpty);
    });
  });

  group('Layout', () {
    test('puts generations in rows and couples side by side', () {
      final layout = layoutFamilyTree(sampleFamily().treeOf('kiran'));
      final c = layout.cards;
      expect(c, hasLength(18));
      expectNoOverlap(layout);
      double y(String id) => c[id]!.top;
      expect(y('gf'), lessThan(y('father')));
      expect(y('father'), lessThan(y('kiran')));
      expect(y('kiran'), lessThan(y('son')));
      expect({y('uncle'), y('aunt'), y('mother'), y('wfather')}, {y('father')});
      expect({y('cousin'), y('wife'), y('sister'), y('sisterh')}, {y('kiran')});
      for (final (a, b) in const [
        ('gf', 'gm'),
        ('father', 'mother'),
        ('kiran', 'wife'),
        ('wfather', 'wmother'),
      ]) {
        expect(c[b]!.left - c[a]!.right, closeTo(28, 0.1), reason: '$a and $b');
      }
      expect(
        c['son']!.left,
        lessThan(c['daughter']!.left),
        reason: 'children keep the order they came in',
      );
      // The children stand under the middle of their parents.
      expect(
        (c['son']!.center.dx + c['daughter']!.center.dx) / 2,
        closeTo((c['kiran']!.center.dx + c['wife']!.center.dx) / 2, 1),
      );
    });

    test('shows places for parents the root lacks', () {
      final f = FakeFamilyRepository()
        ..person('a', 'Kiran')
        ..person('b', 'Nilesh')
        ..relate('b', 'brother', 'a');
      f.missing['a'] = {MissingDetail.father, MissingDetail.mother};
      final layout = layoutFamilyTree(f.treeOf('a'));
      expectNoOverlap(layout);
      final father = layout.cards[missingParentId('father')]!;
      final mother = layout.cards[missingParentId('mother')]!;
      expect(father.left, lessThan(mother.left));
      expect(father.top, lessThan(layout.cards['a']!.top));
      expect(layout.cards['b']!.top, layout.cards['a']!.top);
      expect(
        layout.lines.where((l) => l.loose),
        hasLength(1),
        reason: 'the brother hangs there only through Kiran',
      );
    });

    test('joins the empty place of a mother to the father', () {
      final f = FakeFamilyRepository()
        ..person('a', 'Kiran')
        ..person('p', 'Ramesh')
        ..person('s', 'Priya', gender: 'female')
        ..relate('p', 'father', 'a')
        ..relate('p', 'father', 's');
      f.missing['a'] = {MissingDetail.mother};
      final layout = layoutFamilyTree(f.treeOf('a'));
      expectNoOverlap(layout);
      expect(
        layout.cards[missingParentId('mother')]!.left -
            layout.cards['p']!.right,
        closeTo(28, 0.1),
      );
      expect(layout.lines.where((l) => l.loose), isEmpty);
    });

    test('one person alone', () {
      final f = FakeFamilyRepository()..person('a', 'Kiran');
      expect(layoutFamilyTree(f.treeOf('a')).cards, hasLength(1));
    });

    test('brothers without parents share a line', () {
      final f = FakeFamilyRepository()
        ..person('a', 'A')
        ..person('b', 'B')
        ..person('c', 'C')
        ..relate('a', 'brother', 'b')
        ..relate('b', 'brother', 'c');
      final layout = layoutFamilyTree(f.treeOf('a'));
      expectNoOverlap(layout);
      expect(layout.cards.values.map((r) => r.top).toSet(), hasLength(1));
      expect(layout.size.height, lessThan(200));
    });

    test('an entered grandfather hangs on a dashed line', () {
      final f = FakeFamilyRepository()
        ..person('a', 'A')
        ..person('g', 'G');
      final tree = FamilyTree(
        rootId: 'a',
        people: [for (final p in f.people.values) TreePerson(person: p)],
        links: const [
          TreeLink(
            'g',
            TreeRelation(
              code: 'grandfather',
              kind: 'grandparent',
              labelEn: 'Grandfather',
            ),
            'a',
          ),
        ],
        relations: const [],
      );
      final layout = layoutFamilyTree(tree);
      expect(layout.cards['g']!.top, lessThan(layout.cards['a']!.top));
      expect(layout.lines.single.loose, isTrue);
    });

    test('families of any shape are placed without overlap, quickly', () {
      for (var seed = 0; seed < 40; seed++) {
        final random = Random(seed);
        final f = FakeFamilyRepository();
        final married = <String>{};
        final hasParents = <String>{};
        String add() {
          final id = 'p${f.people.length}';
          f.person(id, id, gender: random.nextBool() ? 'male' : 'female');
          return id;
        }

        bool male(String id) => f.people[id]!.gender == 'male';
        add();
        while (f.people.length < 120) {
          final ids = f.people.keys.toList();
          final at = ids[random.nextInt(ids.length)];
          switch (random.nextInt(5)) {
            case 0 when !married.contains(at):
              final id = 'p${f.people.length}';
              f
                ..person(id, id, gender: male(at) ? 'female' : 'male')
                ..relate(id, male(at) ? 'wife' : 'husband', at);
              married.addAll([id, at]);
            case 1 when hasParents.add(at):
              final id = add();
              f.relate(id, male(id) ? 'father' : 'mother', at);
            case 2:
              final id = add();
              f.relate(id, male(id) ? 'brother' : 'sister', at);
            case 3:
              // Two records already there, whatever their generations.
              final other = ids[random.nextInt(ids.length)];
              if (other != at && random.nextInt(4) == 0) {
                f.relate(at, male(at) ? 'father' : 'mother', other);
              }
            default:
              final id = add();
              f.relate(at, male(at) ? 'father' : 'mother', id);
              hasParents.add(id);
          }
        }
        f.missing['p0'] = {MissingDetail.father, MissingDetail.mother};
        final layout = layoutFamilyTree(f.treeOf('p0'));
        expect(layout.cards.length, greaterThanOrEqualTo(120), reason: '$seed');
        expectNoOverlap(layout);
        for (final line in layout.lines) {
          for (final p in line.points) {
            expect(p.isFinite, isTrue, reason: 'seed $seed');
          }
        }
      }
    });
  });
}
