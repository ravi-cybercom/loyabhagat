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
  testWidgets('saves the devotee with new relatives, linked together', (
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
    // Nobody is asked for a family or its name.
    for (final word in const ['family', 'Family']) {
      expect(
        find.descendant(
          of: _key('devotee-form-scroll'),
          matching: find.textContaining(word),
        ),
        findsNothing,
      );
    }

    await _tap(tester, 'devotee-save');
    expect(family.lastLinkTogether, isTrue);
    expect(
      [
        for (final r in family.lastRelatives!)
          '${r.type.code}:${r.name}:${r.gender}',
      ],
      [
        'father:Ramesh Patel:male',
        'mother:Kokila Patel:female',
        'sister:Priya Patel:female',
      ],
    );
    // The father's name on the record follows the father entered.
    expect(devotees.lastSaved!.fatherName, 'Ramesh Patel');
    // Lands on the profile, which shows the relatives.
    expect(find.text('Kiran Patel'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Priya Patel'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ramesh Patel'), findsWidgets);
  });

  testWidgets('links a relative already recorded; linking can be off', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
    final family = FakeFamilyRepository()..person('1', 'Ramesh Patel');
    await _openForm(tester, devotees, family);
    await _addKnown(tester, 'father', '1', 'Ramesh');
    expect(_key('link-relatives'), findsNothing);
    await _addNew(tester, 'sister', 'Priya');
    await _show(tester, 'link-relatives');
    await _tap(tester, 'link-relatives');
    await _tap(tester, 'devotee-save');
    expect(family.lastRelatives!.first.existing!.id, '1');
    expect(family.lastLinkTogether, isFalse);
  });

  testWidgets('an old database gives a plain message', (tester) async {
    final devotees = FakeDevoteeRepository();
    final family = FakeFamilyRepository();
    await _openForm(tester, devotees, family);
    await _addNew(tester, 'father', 'Ramesh');
    family.failWith = const AppException(
      'Could not find the function public.x in the schema cache',
      code: 'PGRST202',
    );
    await _tap(tester, 'devotee-save');
    expect(find.textContaining('schema cache'), findsNothing);
    expect(find.textContaining('needs a database update'), findsOneWidget);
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
    expect(family.lastRelatives, isNull);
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
    expect(family.lastRelatives, isNull);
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
