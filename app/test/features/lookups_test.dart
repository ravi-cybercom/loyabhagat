import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/geo/geo_models.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_geo.dart';
import '../support/fake_lookups.dart';
import '../support/pump.dart';

const _ra = {
  Permission.devoteeRead,
  Permission.categoryRead,
  Permission.categoryManage,
  Permission.santManage,
  Permission.sevaManage,
};

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.text('Menu'));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Finder get _body => find
    .descendant(
      of: find.byType(ListView).last,
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _body);
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

Future<void> _openKanu(
  WidgetTester tester,
  Set<String> permissions,
  FakeLookupsRepository lookups,
) async {
  final devotees = FakeDevoteeRepository()..add('1', 'Kanu', 'Shah');
  await pumpSignedIn(tester, permissions, devotees: devotees, lookups: lookups);
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Kanu Shah'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('menu shows the lists only with the right permissions', (
    tester,
  ) async {
    await pumpSignedIn(tester, {
      Permission.devoteeRead,
      Permission.devoteeUpdate,
    });
    await _openMenu(tester);
    expect(find.byKey(const Key('menu-categories')), findsNothing);
    expect(find.byKey(const Key('menu-sants')), findsNothing);
    expect(find.byKey(const Key('menu-seva')), findsNothing);
  });

  testWidgets('adds a category and switches one off', (tester) async {
    final lookups = FakeLookupsRepository();
    await pumpSignedIn(tester, _ra, lookups: lookups);
    await _openMenu(tester);
    await _tapKey(tester, 'menu-categories');

    expect(find.text('Good'), findsOneWidget);
    expect(find.text('Fresher'), findsOneWidget);

    await _tapKey(tester, 'category-add');
    await _tapKey(tester, 'lookup-submit');
    expect(lookups.calls.where((c) => c.startsWith('create')), isEmpty);
    await tester.enterText(find.byKey(const Key('lookup-name')), 'Rising');
    await _tapKey(tester, 'lookup-submit');
    expect(lookups.calls, contains('createCategory:Rising'));
    expect(find.text('Rising'), findsOneWidget);

    await _tapKey(tester, 'category-active-c4');
    expect(lookups.calls, contains('updateCategory:c4:Fresher:false'));
    expect(find.textContaining('Switched off'), findsOneWidget);
  });

  testWidgets('a read-only user cannot add or change categories', (
    tester,
  ) async {
    await pumpSignedIn(tester, {
      Permission.devoteeRead,
      Permission.categoryRead,
    });
    await _openMenu(tester);
    await _tapKey(tester, 'menu-categories');
    expect(find.text('Good'), findsOneWidget);
    expect(find.byKey(const Key('category-add')), findsNothing);
    expect(find.byKey(const Key('category-edit-c1')), findsNothing);
  });

  testWidgets('adds a Sant, links a branch and ends the link', (tester) async {
    final lookups = FakeLookupsRepository();
    final geo = FakeGeoRepository()
      ..branchList.add(const Branch(id: 'b1', code: 'AMD', name: 'Ahmedabad'));
    await pumpSignedIn(tester, _ra, lookups: lookups, geo: geo);
    await _openMenu(tester);
    await _tapKey(tester, 'menu-sants');

    await _tapKey(tester, 'sant-add');
    await tester.enterText(find.byKey(const Key('sant-title')), 'Swami');
    await tester.enterText(find.byKey(const Key('sant-name')), 'Gyan');
    await _tapKey(tester, 'sant-submit');
    expect(lookups.calls, contains('createSant:Swami:Gyan'));

    // The new Sant's page opens.
    expect(find.byKey(const Key('sant-branch-add')), findsOneWidget);
    await _tapKey(tester, 'sant-branch-add');
    await _tapKey(tester, 'pick-b1');
    final santId = lookups.santList.single.id;
    expect(lookups.calls, contains('addSantBranch:$santId:b1'));
    final link = lookups.santList.single.branches.single.id;
    expect(find.byKey(Key('sant-branch-$link')), findsOneWidget);

    await _tapKey(tester, 'sant-branch-end-$link');
    await _tapKey(tester, 'sant-branch-end-confirm');
    expect(lookups.calls, contains('endSantBranch:$link'));
    expect(find.byKey(Key('sant-branch-$link')), findsNothing);
    expect(find.byKey(Key('sant-branch-past-$link')), findsOneWidget);

    await _tapKey(tester, 'sant-active');
    expect(lookups.calls, contains('updateSant:$santId:Gyan:false'));
  });

  testWidgets('adds a seva type', (tester) async {
    final lookups = FakeLookupsRepository();
    await pumpSignedIn(tester, _ra, lookups: lookups);
    await _openMenu(tester);
    await tester.ensureVisible(find.byKey(const Key('menu-seva')));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'menu-seva');
    expect(find.text('Temple Seva'), findsOneWidget);

    await _tapKey(tester, 'seva-type-add');
    await tester.enterText(find.byKey(const Key('lookup-name')), 'Music Seva');
    await _tapKey(tester, 'lookup-submit');
    expect(lookups.calls, contains('createSevaType:Music Seva'));
    expect(find.text('Music Seva'), findsOneWidget);
  });

  testWidgets('an editor links Sants and seva but sees no category', (
    tester,
  ) async {
    final lookups = FakeLookupsRepository()
      ..canEditLinks = true
      ..addSant('x1', 'Gyan', title: 'Swami');
    await _openKanu(tester, {
      Permission.devoteeRead,
      Permission.devoteeUpdate,
    }, lookups);

    await _scrollTo(tester, find.byKey(const Key('devotee-sant-add')));
    expect(find.byKey(const Key('category-section')), findsNothing);

    await _tapKey(tester, 'devotee-sant-add');
    await _tapKey(tester, 'pick-x1');
    expect(lookups.calls, contains('addSant:1:x1'));

    await _scrollTo(tester, find.byKey(const Key('devotee-seva-add')));
    await _tapKey(tester, 'devotee-seva-add');
    await _tapKey(tester, 'pick-s2');
    await _tapKey(tester, 'seva-level-experienced');
    expect(lookups.calls, contains('addSeva:1:s2:experienced'));

    final seva = lookups.devoteeSevas['1']!.single.linkId;
    await _scrollTo(tester, find.byKey(Key('devotee-seva-end-$seva')));
    await _tapKey(tester, 'devotee-seva-end-$seva');
    await _tapKey(tester, 'reason-submit');
    expect(find.text('Please give a reason.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('reason')), 'Moved away');
    await _tapKey(tester, 'reason-submit');
    expect(lookups.calls, contains('endSeva:$seva:Moved away'));
    expect(find.byKey(Key('devotee-seva-$seva')), findsNothing);
    expect(find.text('Earlier Sants and seva (1)'), findsOneWidget);
  });

  testWidgets('an admin changes a category and keeps its history', (
    tester,
  ) async {
    final lookups = FakeLookupsRepository()
      ..canSeeCategory = true
      ..canChangeCategory = true;
    await _openKanu(tester, {
      Permission.devoteeRead,
      Permission.categoryRead,
      Permission.categoryManage,
    }, lookups);

    await _scrollTo(tester, find.byKey(const Key('category-change')));
    expect(find.text('No category'), findsOneWidget);
    await _tapKey(tester, 'category-change');
    await _tapKey(tester, 'category-pick-c1');
    await _tapKey(tester, 'category-submit');
    expect(find.text('Please give a reason.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('category-reason')),
      'Regular at sabha',
    );
    await _tapKey(tester, 'category-submit');
    expect(lookups.calls, contains('setCategory:1:c1:Regular at sabha'));

    await _scrollTo(tester, find.byKey(const Key('category-change')));
    await _tapKey(tester, 'category-change');
    await _tapKey(tester, 'category-pick-c3');
    await tester.enterText(
      find.byKey(const Key('category-reason')),
      'Leads seva',
    );
    await _tapKey(tester, 'category-submit');
    expect(lookups.calls, contains('setCategory:1:c3:Leads seva'));
    await _scrollTo(tester, find.byKey(const Key('category-history')));
    expect(find.text('Earlier categories (1)'), findsOneWidget);
  });
}
