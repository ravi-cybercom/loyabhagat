import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/family/family_models.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_addresses.dart';
import '../support/fake_devotees.dart';
import '../support/fake_family.dart';
import '../support/pump.dart';

const _editor = {
  Permission.devoteeRead,
  Permission.devoteeUpdate,
  Permission.familyRead,
  Permission.familyManage,
};

const _reader = {Permission.devoteeRead, Permission.familyRead};

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

/// Ramesh, his wife Kokila, their daughter Priya, and Mohan (Ramesh's father)
/// who lives outside the user's areas.
FakeFamilyRepository _patels({bool canManage = true}) {
  final f = FakeFamilyRepository()..canManage = canManage;
  f
    ..person('1', 'Ramesh Patel')
    ..person('2', 'Kokila Patel', gender: 'female')
    ..person('3', 'Priya Patel', gender: 'female')
    ..person('4', 'Mohan Patel', inScope: false, branch: 'London Branch')
    ..relate('2', 'wife', '1')
    ..relate('3', 'daughter', '1')
    ..relate('4', 'father', '1')
    ..relate('1', 'father', '3');
  return f;
}

FakeDevoteeRepository _devotees() => FakeDevoteeRepository()
  ..add('1', 'Ramesh', 'Patel')
  ..add('2', 'Kokila', 'Patel', gender: 'female')
  ..add('3', 'Priya', 'Patel', gender: 'female')
  ..add('5', 'Amit', 'Shah');

Future<void> _openProfile(
  WidgetTester tester,
  Set<String> permissions,
  FakeFamilyRepository family, {
  required String name,
  FakeAddressRepository? addresses,
}) async {
  await pumpSignedIn(
    tester,
    permissions,
    devotees: _devotees(),
    family: family,
    addresses: addresses,
  );
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the profile shows relatives, entered and worked out', (
    tester,
  ) async {
    final family = _patels(canManage: false);
    family.derived['1'] = [
      DerivedLink(
        code: 'granddaughter',
        labelEn: 'Granddaughter',
        viaName: 'Priya Patel',
        person: family.people['2']!,
      ),
    ];
    await _openProfile(tester, _reader, family, name: 'Ramesh Patel');

    final section = find.byKey(const Key('devotee-family-section'));
    await _scrollTo(tester, section);
    // Relatives only: no named families anywhere.
    expect(find.text('Families'), findsNothing);
    expect(find.text('Patel family'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('devotee-relative-3')),
        matching: find.textContaining('Daughter'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Granddaughter, through Priya Patel'),
      findsOneWidget,
    );
    // No changes for a reader.
    expect(find.byKey(const Key('devotee-family-actions')), findsNothing);
    expect(find.byKey(const Key('devotee-relative-end-3')), findsNothing);
  });

  testWidgets('the family part is hidden when the server refuses it', (
    tester,
  ) async {
    final family = _patels()..denied.add('1');
    await _openProfile(
      tester,
      {Permission.devoteeRead},
      family,
      name: 'Ramesh Patel',
    );
    expect(find.byKey(const Key('devotee-family-section')), findsNothing);
  });

  testWidgets('an editor adds a relative', (tester) async {
    final family = FakeFamilyRepository()..canManage = true;
    family
      ..person('1', 'Ramesh Patel')
      ..person('5', 'Amit Shah');
    await _openProfile(tester, _editor, family, name: 'Ramesh Patel');

    final actions = find.byKey(const Key('devotee-family-actions'));
    await _scrollTo(tester, actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'devotee-add-relative');

    await _tapKey(tester, 'relative-save');
    expect(find.text('Choose the relative'), findsWidgets);

    await _tapKey(tester, 'relative-pick');
    await tester.enterText(
      find.byKey(const Key('devotee-picker-search')),
      'Amit',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'devotee-pick-5');

    // Amit is a man, so only relationships a man can have are offered.
    await _tapKey(tester, 'relative-type');
    expect(find.text('Mother'), findsNothing);
    await tester.tap(find.text('Brother').last);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'relative-save');

    expect(family.calls, contains('addRelationship:5:brother:1'));
    expect(find.text('Relative added'), findsOneWidget);
    expect(find.byKey(const Key('devotee-relative-5')), findsOneWidget);
  });

  testWidgets('a relationship entered by mistake is ended, not deleted', (
    tester,
  ) async {
    final family = _patels();
    await _openProfile(tester, _editor, family, name: 'Ramesh Patel');

    final end = find.byKey(const Key('devotee-relative-end-4'));
    await _scrollTo(tester, end);
    await tester.tap(end);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'relation-end-mistake');
    await tester.enterText(
      find.byKey(const Key('relation-end-reason')),
      'Wrong Mohan',
    );
    await _tapKey(tester, 'relation-end-submit');

    final rel = family.relationships.firstWhere((r) => r.from == '4');
    expect(
      family.calls,
      contains('endRelationship:${rel.id}:mistake:Wrong Mohan'),
    );
    expect(find.byKey(const Key('devotee-relative-4')), findsNothing);
    final history = find.byKey(const Key('devotee-family-history'));
    await _scrollTo(tester, history);
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Entered by mistake: Wrong Mohan'),
      findsOneWidget,
    );
  });

  testWidgets('records a marriage and the bride\'s new branch', (tester) async {
    final family = _patels()..person('5', 'Amit Shah');
    final addresses = FakeAddressRepository()
      ..seed(
        '3',
        AddressType.currentResidential,
        fullAddress: '12 Shanti Nagar',
      );
    await _openProfile(
      tester,
      _editor,
      family,
      name: 'Priya Patel',
      addresses: addresses,
    );

    final actions = find.byKey(const Key('devotee-family-actions'));
    await _scrollTo(tester, actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'devotee-record-marriage');
    expect(find.text('Record a marriage'), findsWidgets);

    await _scrollTo(tester, find.byKey(const Key('marriage-save')));
    await _tapKey(tester, 'marriage-save');
    expect(find.text('Choose the husband or wife'), findsWidgets);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'marriage-spouse');
    await tester.enterText(
      find.byKey(const Key('devotee-picker-search')),
      'Amit',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'devotee-pick-5');

    expect(find.text('Bride: Priya Patel'), findsOneWidget);
    expect(find.text('Groom: Amit Shah'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('marriage-branch')));
    await _tapKey(tester, 'marriage-branch');
    await tester.tap(find.text('Surat').last);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('marriage-save')));
    await _tapKey(tester, 'marriage-save');

    expect(family.calls, contains('marriage:3:5:bride:b2'));
    // Then it offers to change Priya's home address.
    expect(find.text('Update Priya Patel\'s home address?'), findsOneWidget);
    await _tapKey(tester, 'marriage-address-later');

    // Back on her profile, with her husband.
    await _scrollTo(tester, find.byKey(const Key('devotee-relative-5')));
    expect(find.byKey(const Key('devotee-relative-5')), findsOneWidget);
  });

  testWidgets('a marriage needs someone of the other gender', (tester) async {
    final family = _patels();
    await _openProfile(tester, _editor, family, name: 'Ramesh Patel');
    final actions = find.byKey(const Key('devotee-family-actions'));
    await _scrollTo(tester, actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    // Ramesh already has a wife, so no marriage can be recorded.
    expect(find.byKey(const Key('devotee-record-marriage')), findsNothing);
  });

  testWidgets('the address change opens prefilled after a marriage', (
    tester,
  ) async {
    final family = FakeFamilyRepository()..canManage = true;
    family
      ..person('3', 'Priya Patel', gender: 'female')
      ..person('5', 'Amit Shah');
    final addresses = FakeAddressRepository()
      ..seed(
        '3',
        AddressType.currentResidential,
        fullAddress: '12 Shanti Nagar',
      );
    await _openProfile(
      tester,
      _editor,
      family,
      name: 'Priya Patel',
      addresses: addresses,
    );
    final actions = find.byKey(const Key('devotee-family-actions'));
    await _scrollTo(tester, actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'devotee-record-marriage');
    await _tapKey(tester, 'marriage-spouse');
    await tester.enterText(
      find.byKey(const Key('devotee-picker-search')),
      'Amit',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'devotee-pick-5');
    await _scrollTo(tester, find.byKey(const Key('marriage-save')));
    await _tapKey(tester, 'marriage-save');

    expect(family.calls, contains('marriage:3:5:bride:'));
    await _tapKey(tester, 'marriage-address-now');
    // The address form opens with the reason filled in.
    expect(find.text('Marriage'), findsWidgets);
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .any((f) => f.controller?.text == 'Marriage'),
      isTrue,
    );
  });

  group('relationship types', () {
    testWidgets('only admins see the list', (tester) async {
      await pumpSignedIn(tester, _editor);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu-relationships')), findsNothing);
    });

    testWidgets('built-in ones keep their rules', (tester) async {
      final family = FakeFamilyRepository();
      await pumpSignedIn(tester, {
        Permission.relationshipTypeManage,
      }, family: family);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'menu-relationships');

      await _tapKey(tester, 'relationship-type-father');
      expect(find.text('Built in: only the names can change'), findsOneWidget);
      final gender = tester.widget<DropdownButtonFormField<String?>>(
        find.byKey(const Key('relationship-type-gender')),
      );
      expect(gender.onChanged, isNull);
      expect(find.byKey(const Key('relationship-type-active')), findsNothing);
    });

    testWidgets('adds one that is its own reverse', (tester) async {
      final family = FakeFamilyRepository();
      await pumpSignedIn(tester, {
        Permission.relationshipTypeManage,
      }, family: family);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'menu-relationships');

      await _tapKey(tester, 'relationship-type-add');
      await tester.enterText(
        find.byKey(const Key('relationship-type-name')),
        'Cousin',
      );
      for (final key in [
        'relationship-type-inverse-male',
        'relationship-type-inverse-female',
      ]) {
        await _tapKey(tester, key);
        await tester.tap(find.text('The same relationship').last);
        await tester.pumpAndSettle();
      }
      await _tapKey(tester, 'relationship-type-save');

      final created = family.types.last;
      expect(family.calls, contains('createType:Cousin:null:null'));
      expect(
        family.calls,
        contains('updateType:${created.id}:Cousin:${created.id}:${created.id}'),
      );
      final row = find.byKey(Key('relationship-type-${created.code}'));
      await _scrollTo(tester, row);
      expect(row, findsOneWidget);
    });
  });

  test('a marriage request names the moving spouse', () {
    const r = MarriageRequest(brideId: 'b', groomId: 'g', brideMoves: false);
    expect(r.moverId, 'g');
  });
}
