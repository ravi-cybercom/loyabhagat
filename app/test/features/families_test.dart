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

/// The Patel family: Ramesh (head), Kokila and their daughter Priya, and
/// Mohan (Ramesh's father) who lives outside the user's areas.
FakeFamilyRepository _patels({bool canManage = true}) {
  final f = FakeFamilyRepository()..canManage = canManage;
  f
    ..person('1', 'Ramesh Patel', address: '12 Shanti Nagar')
    ..person('2', 'Kokila Patel', gender: 'female')
    ..person(
      '3',
      'Priya Patel',
      gender: 'female',
      address: '4 Station Road',
      previousAddress: '12 Shanti Nagar',
    )
    ..person('4', 'Mohan Patel', inScope: false, branch: 'London Branch')
    ..addFamily(
      'Patel family',
      id: 'f1',
      headId: '1',
      members: ['1', '2', '3', '4'],
    )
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
  testWidgets('lists families and searches them', (tester) async {
    final family = _patels()..addFamily('Shah family', id: 'f2');
    await pumpSignedIn(tester, _reader, family: family);
    await tester.tap(find.text('Families'));
    await tester.pumpAndSettle();

    expect(find.text('Patel family'), findsOneWidget);
    expect(find.text('Shah family'), findsOneWidget);
    expect(find.textContaining('Head: Ramesh Patel'), findsOneWidget);
    // Readers cannot add families.
    expect(find.byKey(const Key('family-add')), findsNothing);

    await tester.enterText(find.byKey(const Key('families-search')), 'shah');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Patel family'), findsNothing);
    expect(find.text('Shah family'), findsOneWidget);
  });

  testWidgets('an editor adds a family and lands on it', (tester) async {
    final family = FakeFamilyRepository()..canManage = true;
    await pumpSignedIn(tester, _editor, family: family);
    await tester.tap(find.text('Families'));
    await tester.pumpAndSettle();
    expect(find.text('No families yet.'), findsOneWidget);

    await _tapKey(tester, 'family-add');
    await _tapKey(tester, 'family-save');
    expect(find.text('Enter a family name'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('family-name')),
      'Desai family',
    );
    await _tapKey(tester, 'family-branch');
    await tester.tap(find.text('Surat').last);
    await tester.pumpAndSettle();
    await _tapKey(tester, 'family-save');

    expect(family.calls, contains('createFamily:Desai family:b2'));
    expect(find.textContaining('FAM-00001'), findsOneWidget);
    expect(find.text('No members yet.'), findsOneWidget);
  });

  testWidgets('a family shows relations, addresses and who is outside', (
    tester,
  ) async {
    final family = _patels(canManage: false);
    await pumpSignedIn(tester, _reader, family: family);
    await tester.tap(find.text('Families'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Patel family'));
    await tester.pumpAndSettle();

    final priya = find.byKey(const Key('family-member-3'));
    expect(
      find.descendant(of: priya, matching: find.textContaining('Daughter')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: priya,
        matching: find.textContaining('Lives at 4 Station Road'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: priya,
        matching: find.textContaining('Earlier: 12 Shanti Nagar'),
      ),
      findsOneWidget,
    );
    final ramesh = find.byKey(const Key('family-member-1'));
    expect(
      find.descendant(of: ramesh, matching: find.textContaining('This person')),
      findsOneWidget,
    );

    // Mohan is outside the user's areas: no address, and no profile opens.
    final mohan = find.byKey(const Key('family-member-4'));
    expect(
      find.descendant(
        of: mohan,
        matching: find.textContaining('Outside your areas'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: mohan, matching: find.textContaining('Lives at')),
      findsNothing,
    );
    expect(
      tester
          .widget<ListTile>(
            find.descendant(of: mohan, matching: find.byType(ListTile)),
          )
          .onTap,
      isNull,
    );
    // A reader gets no member menu and no add button.
    expect(find.byKey(const Key('family-member-menu-1')), findsNothing);
    expect(find.byKey(const Key('family-add-member')), findsNothing);
  });

  testWidgets('a member leaves the family and stays in its history', (
    tester,
  ) async {
    final family = _patels();
    await pumpSignedIn(tester, _editor, family: family);
    await tester.tap(find.text('Families'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Patel family'));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'family-member-menu-2');
    await _tapKey(tester, 'family-member-leave');
    await _tapKey(tester, 'reason-submit');
    expect(find.text('Please give a reason.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('reason')), 'Moved out');
    await _tapKey(tester, 'reason-submit');

    expect(family.calls.where((c) => c.startsWith('endMembership:')), [
      'endMembership:${family.memberships[1].id}:Moved out',
    ]);
    expect(find.byKey(const Key('family-member-2')), findsNothing);
    await _scrollTo(tester, find.byKey(const Key('family-history')));
    await _tapKey(tester, 'family-history');
    expect(find.textContaining('Left: Moved out'), findsOneWidget);
  });

  testWidgets('a different member can become the head', (tester) async {
    final family = _patels();
    await pumpSignedIn(tester, _editor, family: family);
    await tester.tap(find.text('Families'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Patel family'));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'family-member-menu-2');
    await _tapKey(tester, 'family-member-head');
    expect(family.calls, contains('updateFamily:f1:Patel family:2'));
  });

  testWidgets('the profile shows families, relatives and worked-out ones', (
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
    expect(
      find.descendant(of: section, matching: find.text('Patel family')),
      findsOneWidget,
    );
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

  testWidgets('records a marriage: the bride joins the groom\'s family', (
    tester,
  ) async {
    final family = _patels()
      ..person('5', 'Amit Shah')
      ..addFamily('Shah family', id: 'f2', headId: '5', members: ['5']);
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
    // The groom's main family is offered to join.
    await _scrollTo(tester, find.byKey(const Key('marriage-family')));
    expect(find.text('Shah family (FAM-00002)'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const Key('marriage-branch')));
    await _tapKey(tester, 'marriage-branch');
    await tester.tap(find.text('Surat').last);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('marriage-save')));
    await _tapKey(tester, 'marriage-save');

    expect(family.calls, contains('marriage:3:5:bride:join:f2:b2'));
    // Then it offers to change Priya's home address.
    expect(find.text('Update Priya Patel\'s home address?'), findsOneWidget);
    await _tapKey(tester, 'marriage-address-later');

    // Back on her profile: the Shah family is now her main family, and
    // the Patel family stays.
    final section = find.byKey(const Key('devotee-family-section'));
    await _scrollTo(tester, section);
    expect(
      find.descendant(of: section, matching: find.text('Shah family')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: section, matching: find.text('Patel family')),
      findsOneWidget,
    );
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
    await _scrollTo(tester, find.byKey(const Key('marriage-mode-none')));
    await _tapKey(tester, 'marriage-mode-none');
    await _scrollTo(tester, find.byKey(const Key('marriage-save')));
    await _tapKey(tester, 'marriage-save');

    expect(family.calls, contains('marriage:3:5:bride:none::'));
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
    const r = MarriageRequest(
      brideId: 'b',
      groomId: 'g',
      brideMoves: false,
      familyMode: MarriageFamilyMode.none,
    );
    expect(r.moverId, 'g');
    expect(MarriageFamilyMode.newFamily.code, 'new');
  });
}
