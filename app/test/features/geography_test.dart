import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/geo/geo_models.dart';

import '../support/fake_geo.dart';
import '../support/fakes.dart';
import '../support/pump.dart';

Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.text('Menu'));
  await tester.pumpAndSettle();
}

Future<void> pickPlace(WidgetTester tester, String query, String id) async {
  await tester.enterText(find.byKey(const Key('geo-search')), query);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('geo-hit-$id')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('menu shows places and branches only with permission', (
    tester,
  ) async {
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await openMenu(tester);
    expect(find.byKey(const Key('menu-geography')), findsNothing);
    expect(find.byKey(const Key('menu-branches')), findsNothing);
  });

  testWidgets('menu shows the user\'s areas', (tester) async {
    await pumpSignedIn(
      tester,
      {},
      profile: profileWith(scopes: ['Ahmedabad, Gujarat, India']),
    );
    await openMenu(tester);
    expect(find.text('Your areas: Ahmedabad, Gujarat, India'), findsOneWidget);
  });

  testWidgets('browse the tree and add a district', (tester) async {
    final geo = FakeGeoRepository();
    await pumpSignedIn(tester, {Permission.geographyManage}, geo: geo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-geography')));
    await tester.pumpAndSettle();

    expect(find.text('India'), findsOneWidget);
    await tester.tap(find.text('India'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gujarat'));
    await tester.pumpAndSettle();
    expect(find.text('Ahmedabad'), findsOneWidget);
    expect(find.text('Surat'), findsOneWidget);

    await tester.tap(find.byKey(const Key('geo-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('place-submit')));
    await tester.pump();
    expect(find.text('Enter a name.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('place-name')), 'Vav-Tharad');
    await tester.enterText(find.byKey(const Key('place-name-gu')), 'વાવ-થરાદ');
    await tester.tap(find.byKey(const Key('place-submit')));
    await tester.pumpAndSettle();
    expect(geo.calls.single, 'create:gj:district:Vav-Tharad:વાવ-થરાદ:');
    expect(find.text('Vav-Tharad'), findsOneWidget);

    // Breadcrumb back to the top.
    await tester.tap(find.text('Places').first);
    await tester.pumpAndSettle();
    expect(find.text('India'), findsOneWidget);
  });

  testWidgets('turn a place off and move another', (tester) async {
    final geo = FakeGeoRepository();
    await pumpSignedIn(tester, {Permission.geographyManage}, geo: geo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-geography')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('India'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('geo-menu-mh')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(geo.calls.last, 'update:mh:Maharashtra:false');
    expect(find.textContaining('Off'), findsOneWidget);

    await tester.tap(find.text('Gujarat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('geo-menu-srt')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await pickPlace(tester, 'india', 'in');
    expect(geo.calls.last, 'move:srt:in');
    expect(find.text('Surat'), findsNothing);
  });

  testWidgets('create a branch and manage what it serves', (tester) async {
    final geo = FakeGeoRepository()
      ..branchList.add(
        Branch(
          id: 'b1',
          code: 'AMD',
          name: 'Ahmedabad Branch',
          coverage: [coverage('c1', 'amd', 'Ahmedabad, Gujarat, India')],
        ),
      )
      ..history['b1'] = [
        coverage('c1', 'amd', 'Ahmedabad, Gujarat, India'),
        coverage('c0', 'srt', 'Surat, Gujarat, India', to: DateTime(2026, 6)),
      ];
    await pumpSignedIn(tester, {Permission.branchManage}, geo: geo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-branches')));
    await tester.pumpAndSettle();
    expect(find.text('Ahmedabad Branch'), findsOneWidget);

    await tester.tap(find.byKey(const Key('branch-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('branch-code')), 'a');
    await tester.enterText(find.byKey(const Key('branch-name')), 'Surat');
    await tester.tap(find.byKey(const Key('branch-submit')));
    await tester.pump();
    expect(geo.calls, isEmpty);
    await tester.enterText(find.byKey(const Key('branch-code')), 'srt');
    await tester.tap(find.byKey(const Key('branch-submit')));
    await tester.pumpAndSettle();
    expect(geo.calls.single, 'createBranch:SRT:Surat');

    await tester.tap(find.text('Ahmedabad Branch'));
    await tester.pumpAndSettle();
    expect(find.text('Earlier places'), findsOneWidget);
    expect(find.text('Surat, Gujarat, India'), findsOneWidget);

    await tester.tap(find.byKey(const Key('coverage-add')));
    await tester.pumpAndSettle();
    await pickPlace(tester, 'surat', 'srt');
    expect(geo.calls.last, 'addCoverage:b1:srt');

    await tester.tap(find.byKey(const Key('coverage-end-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('coverage-end-confirm')));
    await tester.pumpAndSettle();
    expect(geo.calls.last, 'endCoverage:c1');
  });

  testWidgets('give a user a place and a branch as areas', (tester) async {
    final admin = FakeAdminRepository(
      users: [adminUser()],
      roles: [editorRole],
      permissions: permissionCatalog,
    );
    final geo = FakeGeoRepository()
      ..branchList.add(
        const Branch(id: 'b1', code: 'AMD', name: 'Ahmedabad Branch'),
      );
    await pumpSignedIn(tester, {Permission.userManage}, admin: admin, geo: geo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-users')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ravi Shah'));
    await tester.pumpAndSettle();

    final addPlace = find.byKey(const Key('areas-add-place'));
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(addPlace, 200, scrollable: list);
    // Lift it clear of the bottom navigation bar.
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('areas-none')), findsOneWidget);
    await tester.tap(addPlace);
    await tester.pumpAndSettle();
    await pickPlace(tester, 'ahmed', 'amd');
    expect(find.text('Ahmedabad, Gujarat, India'), findsOneWidget);

    await tester.tap(find.byKey(const Key('areas-add-branch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-branch-b1')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('areas-save')));
    await tester.pumpAndSettle();
    expect(geo.calls.last, 'scopes:${adminUser().userId}:amd:b1');
  });
}
