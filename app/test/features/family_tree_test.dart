import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/router.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/family/family_tree.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_family.dart';
import '../support/pump.dart';
import '../support/sample_family.dart';

const _staff = {
  Permission.devoteeRead,
  Permission.devoteeCreate,
  Permission.devoteeUpdate,
  Permission.familyRead,
  Permission.familyManage,
};
const _self = {
  Permission.selfRead,
  Permission.selfFamilyRead,
  Permission.selfRequestChange,
};

Finder _key(String key) => find.byKey(Key(key));

Finder _within(String key, String text) =>
    find.descendant(of: _key(key), matching: find.text(text));

Future<void> _go(WidgetTester tester, String path) async {
  ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
      .read(routerProvider)
      .go(path);
  await tester.pumpAndSettle();
}

String _path(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
        .read(routerProvider)
        .state
        .uri
        .toString();

/// Shows everyone, so any card can be tapped.
Future<void> _tapPerson(WidgetTester tester, String key) async {
  await tester.tap(_key('tree-fit'));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _tapInSheet(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('staff choose a devotee and see the whole family', (
    tester,
  ) async {
    final family = sampleFamily();
    final devotees = FakeDevoteeRepository();
    final id = await devotees.create(
      const DevoteeDraft(
        firstName: 'Kiran',
        surname: 'Patel',
        gender: 'male',
        branchId: 'b1',
      ),
    );
    family
      ..person(id, 'Kiran Patel')
      ..relate('father', 'father', id);
    await pumpSignedIn(tester, _staff, family: family, devotees: devotees);
    await tester.tap(find.text('Family tree'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose a devotee to see'), findsOneWidget);

    await tester.tap(_key('tree-choose'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Kiran');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Kiran Patel').last);
    await tester.pumpAndSettle();

    expect(_path(tester), '/family-tree?of=$id');
    expect(_within('tree-person-$id', 'Selected devotee'), findsOneWidget);
    expect(_within('tree-person-uncle', "Father's brother"), findsOneWidget);
    expect(find.text('19 people'), findsOneWidget);

    // The tab opens there again.
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Family tree'));
    await tester.pumpAndSettle();
    expect(_key('tree-person-$id'), findsOneWidget);
  });

  testWidgets('a person shows how they are connected and what is missing', (
    tester,
  ) async {
    await pumpSignedIn(tester, _staff, family: sampleFamily());
    await _go(tester, '/family-tree?of=kiran');
    expect(_within('tree-person-uncle', '1 missing'), findsOneWidget);
    expect(_within('tree-person-gf', '1 missing'), findsNothing);

    await _tapPerson(tester, 'tree-person-uncle');
    expect(find.text('How they are connected'), findsOneWidget);
    expect(find.textContaining('Brother: ', findRichText: true), findsNothing);
    expect(
      find.textContaining('Son: Suresh Patel', findRichText: true),
      findsOneWidget,
    );
    expect(_key('tree-missing-detail-address'), findsOneWidget);

    await _tapInSheet(tester, 'tree-from-here');
    expect(_path(tester), '/family-tree?of=uncle');
    expect(_within('tree-person-uncle', 'Selected devotee'), findsOneWidget);
    expect(_within('tree-person-kiran', "Brother's son"), findsOneWidget);
  });

  testWidgets('staff open and change a relative, and the tree reloads', (
    tester,
  ) async {
    final family = sampleFamily();
    await pumpSignedIn(tester, _staff, family: family);
    await _go(tester, '/family-tree?of=kiran');

    await _tapPerson(tester, 'tree-person-father');
    await _tapInSheet(tester, 'tree-open');
    expect(_path(tester), '/devotees/father');
    family.calls.clear();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(family.calls, contains('familyTree:kiran'));

    await _tapPerson(tester, 'tree-person-father');
    await _tapInSheet(tester, 'tree-edit');
    expect(_path(tester), '/devotees/father/edit');
  });

  testWidgets('without the right to change, there is no edit', (tester) async {
    final family = sampleFamily();
    family.missing['kiran'] = {MissingDetail.father};
    await pumpSignedIn(tester, const {
      Permission.devoteeRead,
      Permission.familyRead,
    }, family: family);
    await _go(tester, '/family-tree?of=kiran');
    await _tapPerson(tester, 'tree-person-uncle');
    expect(_key('tree-open'), findsOneWidget);
    expect(_key('tree-edit'), findsNothing);
  });

  testWidgets('someone outside the areas does not open', (tester) async {
    final family = sampleFamily()
      ..person('wife', 'Hetal Patel', gender: 'female', inScope: false);
    await pumpSignedIn(tester, _staff, family: family);
    await _go(tester, '/family-tree?of=kiran');
    await _tapPerson(tester, 'tree-person-wife');
    expect(find.text('Outside your areas'), findsOneWidget);
    expect(_key('tree-open'), findsNothing);
    expect(_key('tree-from-here'), findsNothing);
  });

  testWidgets('the list of missing details leads to each person', (
    tester,
  ) async {
    await pumpSignedIn(tester, _staff, family: sampleFamily());
    await _go(tester, '/family-tree?of=kiran');
    expect(find.text('3 people have missing details'), findsOneWidget);
    await tester.tap(_key('tree-missing'));
    await tester.pumpAndSettle();
    expect(_key('tree-missing-gm'), findsOneWidget);
    expect(_key('tree-missing-gf'), findsNothing);
    await tester.tap(_key('tree-missing-uncle'));
    await tester.pumpAndSettle();
    expect(_key('tree-sheet'), findsOneWidget);
    expect(_key('tree-edit'), findsOneWidget);
  });

  testWidgets('a missing father is added as a new devotee', (tester) async {
    final devotees = FakeDevoteeRepository();
    final id = await devotees.create(
      const DevoteeDraft(
        firstName: 'Kiran',
        surname: 'Patel',
        gender: 'male',
        branchId: 'b1',
      ),
    );
    final family = FakeFamilyRepository()
      ..canManage = true
      ..devotees = devotees
      ..person(id, 'Kiran Patel');
    family.missing[id] = {MissingDetail.father, MissingDetail.mother};
    await pumpSignedIn(tester, _staff, family: family, devotees: devotees);
    await _go(tester, '/family-tree?of=$id');
    expect(find.text('Not added yet'), findsNWidgets(2));

    await _tapPerson(tester, 'tree-missing:father');
    expect(find.text('Father of Kiran Patel'), findsOneWidget);
    await tester.tap(_key('tree-add-new'));
    await tester.pumpAndSettle();
    expect(find.text('Patel'), findsOneWidget);
    expect(
      tester.widget<SegmentedButton<String>>(_key('devotee-gender')).selected,
      {'male'},
    );
    await tester.ensureVisible(_key('relative-row-0'));
    expect(_within('relative-row-0', 'Kiran Patel'), findsOneWidget);
    expect(find.textContaining('Son, '), findsOneWidget);
  });

  testWidgets('a missing mother can be someone already recorded', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository();
    final mother = await devotees.create(
      const DevoteeDraft(
        firstName: 'Kokila',
        surname: 'Patel',
        gender: 'female',
        branchId: 'b1',
      ),
    );
    final family = FakeFamilyRepository()
      ..canManage = true
      ..person('a', 'Kiran Patel')
      ..person(mother, 'Kokila Patel', gender: 'female');
    family.missing['a'] = {MissingDetail.mother};
    await pumpSignedIn(tester, _staff, family: family, devotees: devotees);
    await _go(tester, '/family-tree?of=a');
    await _tapPerson(tester, 'tree-missing:mother');
    await tester.tap(_key('tree-add-recorded'));
    await tester.pumpAndSettle();
    await tester.tap(_key('relative-pick'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Kokila');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Kokila Patel').last);
    await tester.pumpAndSettle();
    await tester.tap(_key('relative-save'));
    await tester.pumpAndSettle();
    expect(family.calls, contains('addRelationship:$mother:mother:a'));
    expect(_key('tree-person-$mother'), findsOneWidget);
  });

  testWidgets('a devotee sees their own family and changes nothing', (
    tester,
  ) async {
    final family = sampleFamily()..me = 'kiran';
    family.missing['kiran'] = {MissingDetail.mobile};
    await pumpSignedIn(tester, _self, family: family);
    await tester.tap(find.text('Family tree'));
    await tester.pumpAndSettle();
    expect(family.calls, contains('myFamilyTree'));
    expect(_within('tree-person-kiran', 'You'), findsOneWidget);
    expect(_key('tree-choose'), findsNothing);

    await _tapPerson(tester, 'tree-person-uncle');
    expect(find.text('How they are connected'), findsOneWidget);
    expect(_key('tree-missing-detail-address'), findsOneWidget);
    for (final key in const ['tree-open', 'tree-edit', 'tree-from-here']) {
      expect(_key(key), findsNothing);
    }
    Navigator.of(tester.element(_key('tree-sheet'))).pop();
    await tester.pumpAndSettle();
    await _tapPerson(tester, 'tree-person-kiran');
    await _tapInSheet(tester, 'tree-ask');
    expect(_path(tester), '/home/request-change');
  });

  testWidgets('a devotee cannot open another tree by its address', (
    tester,
  ) async {
    final family = sampleFamily()..me = 'kiran';
    await pumpSignedIn(tester, _self, family: family);
    await _go(tester, '/family-tree?of=uncle');
    expect(family.calls, isNot(contains('familyTree:uncle')));
    expect(_within('tree-person-kiran', 'You'), findsOneWidget);
  });

  testWidgets('zoom buttons change the size', (tester) async {
    await pumpSignedIn(tester, _staff, family: sampleFamily());
    await _go(tester, '/family-tree?of=kiran');
    double width() => tester.getRect(_key('tree-person-kiran')).width;
    await tester.tap(_key('tree-center'));
    await tester.pumpAndSettle();
    final normal = width();
    await tester.tap(_key('tree-zoom-in'));
    await tester.pumpAndSettle();
    expect(width(), greaterThan(normal));
    await tester.tap(_key('tree-fit'));
    await tester.pumpAndSettle();
    expect(width(), lessThan(normal));
  });
}
