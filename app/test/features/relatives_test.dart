import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_family.dart';
import '../support/pump.dart';

const _editor = {
  Permission.devoteeRead,
  Permission.devoteeCreate,
  Permission.familyRead,
  Permission.familyManage,
};

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, String key) async {
  final form = find
      .descendant(
        of: _key('devotee-form-scroll'),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(_key(key), 200, scrollable: form);
  await tester.pumpAndSettle();
  unawaited(
    Scrollable.ensureVisible(tester.element(_key(key)), alignment: 0.5),
  );
  await tester.pumpAndSettle();
}

/// Opens the add form and fills in the devotee: Kiran Patel, in Surat.
Future<void> _openForm(
  WidgetTester tester,
  FakeDevoteeRepository devotees,
  FakeFamilyRepository family, {
  Set<String> permissions = _editor,
}) async {
  family
    ..devotees = devotees
    ..canManage = true;
  await pumpSignedIn(tester, permissions, devotees: devotees, family: family);
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
  await _tap(tester, 'devotee-add');
  await tester.enterText(_key('devotee-first'), 'Kiran');
  await tester.enterText(_key('devotee-surname'), 'Patel');
  await _show(tester, 'devotee-gender');
  await tester.tap(find.text('Male'));
  await _show(tester, 'devotee-branch-select');
  await _tap(tester, 'devotee-branch-select');
  await tester.tap(find.text('Surat').last);
  await tester.pumpAndSettle();
}

Future<void> _addNew(WidgetTester tester, String type, String first) async {
  await _show(tester, 'relative-add-$type');
  await _tap(tester, 'relative-add-$type');
  await tester.enterText(_key('relative-entry-first'), first);
  await _tap(tester, 'relative-entry-save');
}

Future<void> _addKnown(
  WidgetTester tester,
  String type,
  String id,
  String name,
) async {
  await _show(tester, 'relative-add-$type');
  await _tap(tester, 'relative-add-$type');
  await tester.tap(find.text('Already a devotee'));
  await tester.pumpAndSettle();
  await _tap(tester, 'relative-entry-pick');
  await tester.enterText(_key('devotee-picker-search'), name);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await _tap(tester, 'devotee-pick-$id');
  await _tap(tester, 'relative-entry-save');
}

void main() {
  testWidgets('saves the devotee with new relatives in one new family', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository();
    final family = FakeFamilyRepository();
    await _openForm(tester, devotees, family);
    await _addNew(tester, 'father', 'Ramesh');
    await _addNew(tester, 'mother', 'Kokila');
    await _addNew(tester, 'sister', 'Priya');

    // One father and one mother only; more sisters can follow.
    expect(_key('relative-add-father'), findsNothing);
    expect(_key('relative-add-sister'), findsOneWidget);
    expect(find.text('Ramesh Patel'), findsWidgets);
    await _show(tester, 'new-family-name');
    expect(find.text('Patel family'), findsOneWidget);

    await _tap(tester, 'devotee-save');
    expect(find.text('Saved in Patel family'), findsOneWidget);
    final plan = family.lastPlan!;
    expect(plan.newFamilyName, 'Patel family');
    expect(plan.linkRelatives, isTrue);
    expect(
      [for (final r in plan.relatives) '${r.type.code}:${r.name}:${r.gender}'],
      [
        'father:Ramesh Patel:male',
        'mother:Kokila Patel:female',
        'sister:Priya Patel:female',
      ],
    );
    // The father's name on the record follows the father entered.
    expect(devotees.lastSaved!.fatherName, 'Ramesh Patel');
    // Lands on the profile, which shows the family.
    expect(find.text('Kiran Patel'), findsWidgets);
    expect(family.memberships.map((m) => m.familyId).toSet(), hasLength(1));
    expect(family.memberships, hasLength(4));
  });

  testWidgets('joins the family of a relative already recorded', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
    final family = FakeFamilyRepository()
      ..person('1', 'Ramesh Patel')
      ..addFamily('Patel Maninagar', id: 'f1', headId: '1', members: ['1']);
    await _openForm(tester, devotees, family);
    await _addKnown(tester, 'father', '1', 'Ramesh');

    await _show(tester, 'family-choice');
    expect(find.text('Patel Maninagar'), findsOneWidget);
    expect(_key('new-family-name'), findsNothing);
    await _tap(tester, 'devotee-save');
    expect(family.lastPlan!.familyId, 'f1');
    expect(family.lastPlan!.relatives.single.existing!.id, '1');
  });

  testWidgets('a new family can be chosen instead, and says who stays', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
    final family = FakeFamilyRepository()
      ..person('1', 'Ramesh Patel')
      ..addFamily('Patel Maninagar', id: 'f1', members: ['1']);
    await _openForm(tester, devotees, family);
    await _addKnown(tester, 'father', '1', 'Ramesh');
    await _show(tester, 'family-choice');
    await _tap(tester, 'family-choice');
    await tester.tap(find.text('New family').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Stays in Patel Maninagar'), findsOneWidget);

    // A name is needed.
    await _show(tester, 'new-family-name');
    await tester.enterText(_key('new-family-name'), '');
    await _tap(tester, 'devotee-save');
    expect(family.lastPlan, isNull);
    await _show(tester, 'new-family-name');
    await tester.enterText(_key('new-family-name'), 'Kiran household');
    await _tap(tester, 'devotee-save');
    expect(family.lastPlan!.newFamilyName, 'Kiran household');
    expect(family.lastPlan!.familyId, isNull);
  });

  testWidgets('a devotee without relatives can join a family', (tester) async {
    final devotees = FakeDevoteeRepository();
    final family = FakeFamilyRepository()..addFamily('Shah family', id: 'f1');
    await _openForm(tester, devotees, family);
    await _show(tester, 'family-choose-existing');
    await _tap(tester, 'family-choose-existing');
    await _tap(tester, 'family-pick-f1');
    expect(_key('family-chosen'), findsOneWidget);
    await _tap(tester, 'devotee-save');
    expect(family.lastPlan!.familyId, 'f1');
    expect(family.lastPlan!.membershipType, 'birth');
  });

  testWidgets('relatives can be changed and removed; none saves as before', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository();
    final family = FakeFamilyRepository();
    await _openForm(tester, devotees, family);
    await _addNew(tester, 'brother', 'Nilesh');
    await _show(tester, 'relative-row-0');
    await _tap(tester, 'relative-row-0');
    await tester.enterText(_key('relative-entry-first'), 'Nilay');
    await _tap(tester, 'relative-entry-save');
    expect(find.text('Nilay Patel'), findsOneWidget);
    await _tap(tester, 'relative-remove-0');
    expect(find.text('Nilay Patel'), findsNothing);

    await _tap(tester, 'devotee-save');
    expect(family.lastPlan, isNull);
    expect(devotees.calls, contains('create'));
  });

  testWidgets('checks the relative before adding them', (tester) async {
    final devotees = FakeDevoteeRepository()
      ..add('2', 'Kokila', 'Patel', gender: 'female');
    final family = FakeFamilyRepository()
      ..person('2', 'Kokila Patel', gender: 'female');
    await _openForm(tester, devotees, family);
    await _show(tester, 'relative-add-other');
    await _tap(tester, 'relative-add-other');
    await _tap(tester, 'relative-entry-save');
    expect(find.text('Choose the relationship'), findsOneWidget);
    expect(find.text('Required'), findsWidgets);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // A woman cannot be the father.
    await _addKnown(tester, 'father', '2', 'Kokila');
    expect(
      find.textContaining('Kokila Patel cannot have this relationship'),
      findsOneWidget,
    );
  });

  testWidgets('a wife does not fit once the devotee is a woman', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository();
    final family = FakeFamilyRepository();
    await _openForm(tester, devotees, family);
    expect(_key('relative-add-husband'), findsNothing);
    await _addNew(tester, 'wife', 'Hetal');
    await tester.drag(_key('devotee-form-scroll'), const Offset(0, 3000));
    await tester.pumpAndSettle();
    await _show(tester, 'devotee-gender');
    await tester.tap(find.text('Female'));
    await tester.pumpAndSettle();
    await _tap(tester, 'devotee-save');
    expect(family.lastPlan, isNull);
    // The message is on screen although Save was pressed further down.
    expect(
      find.textContaining('does not match this devotee').hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('a refused save keeps everything entered', (tester) async {
    final devotees = FakeDevoteeRepository();
    final family = FakeFamilyRepository();
    await _openForm(tester, devotees, family);
    await _addNew(tester, 'father', 'Ramesh');
    family.failWith = const AppException('that branch is outside your areas');
    await _tap(tester, 'devotee-save');
    expect(
      find.text('that branch is outside your areas').hitTestable(),
      findsOneWidget,
    );
    await _show(tester, 'relative-row-0');
    expect(find.text('Ramesh Patel'), findsWidgets);
  });

  testWidgets('without the family permission the form has no family part', (
    tester,
  ) async {
    await _openForm(
      tester,
      FakeDevoteeRepository(),
      FakeFamilyRepository(),
      permissions: {Permission.devoteeRead, Permission.devoteeCreate},
    );
    expect(_key('relative-add-father'), findsNothing);
  });
}
