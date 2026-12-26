import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/menu_tools.dart';
import 'package:loya_bhagat/app/route_extra.dart';
import 'package:loya_bhagat/core/auth/auth_providers.dart';
import 'package:loya_bhagat/core/auth/auth_repository.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/auth/supabase_auth_repository.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';
import 'package:loya_bhagat/core/settings/display_prefs.dart';
import 'package:loya_bhagat/features/dashboard/dashboard_charts.dart';
import 'package:loya_bhagat/features/dashboard/dashboard_wide.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_devotees.dart';
import '../support/fakes.dart';
import '../support/pump.dart';

const _tools = {
  Permission.registrationReview,
  Permission.changeRequestReview,
  Permission.importRun,
  Permission.userManage,
  Permission.roleManage,
  Permission.geographyManage,
  Permission.branchManage,
  Permission.categoryManage,
  Permission.santManage,
  Permission.sevaManage,
  Permission.relationshipTypeManage,
  Permission.auditRead,
  Permission.settingsManage,
  Permission.devoteeErase,
};

void _screen(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a computer screen shows the side menu, a phone the tabs', (
    tester,
  ) async {
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {Permission.devoteeRead, Permission.userManage});
    expect(find.byKey(const Key('side-menu')), findsOneWidget);
    expect(find.byKey(const Key('side-/menu/users')), findsOneWidget);
    expect(find.byKey(const Key('side-/menu/roles')), findsNothing);

    tester.view.physicalSize = const Size(400, 900);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('side-menu')), findsNothing);
  });

  testWidgets('the side menu opens a tool', (tester) async {
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {Permission.devoteeRead, Permission.userManage});
    await tester.tap(find.byKey(const Key('side-/menu/users')));
    await tester.pumpAndSettle();
    expect(find.text('Search by name, email or phone'), findsOneWidget);
  });

  testWidgets('the side menu and the Menu tab list the same tools', (
    tester,
  ) async {
    _screen(tester, const Size(1366, 3000));
    await pumpSignedIn(tester, _tools);
    final tools = menuToolsFor(PermissionSet(_tools));
    expect(tools, hasLength(_tools.length));
    for (final t in tools) {
      expect(find.byKey(Key('side-${t.path}')), findsOneWidget);
    }
    // What else the Menu tab has is in the account menu.
    expect(find.byKey(const Key('side-/menu')), findsNothing);
  });

  testWidgets('folding the side menu leaves its icons and is remembered', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {Permission.devoteeRead, Permission.userManage});
    expect(find.text('Users'), findsOneWidget);
    await _tap(tester, 'side-fold');
    expect(find.text('Users'), findsNothing);
    expect(find.byKey(const Key('side-/menu/users')), findsOneWidget);
    expect((await DisplayPrefs.load()).menuFolded, isTrue);
  });

  testWidgets('one tap changes the theme, and it is remembered', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {Permission.devoteeRead});
    Brightness now() =>
        Theme.of(tester.element(find.byKey(const Key('side-menu')))).brightness;
    expect(now(), Brightness.light);
    await _tap(tester, 'theme-button');
    expect(now(), Brightness.dark);
    expect((await DisplayPrefs.load()).themeMode, ThemeMode.dark);

    await _tap(tester, 'account-menu');
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(now(), Brightness.light);
    expect((await DisplayPrefs.load()).themeMode, ThemeMode.system);
  });

  testWidgets('the phone has the theme choice on the Menu tab', (tester) async {
    SharedPreferences.setMockInitialValues({});
    _screen(tester, const Size(400, 900));
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect((await DisplayPrefs.load()).themeMode, ThemeMode.dark);
  });

  testWidgets('the top search finds devotees and pages', (tester) async {
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {
      Permission.devoteeRead,
      Permission.userManage,
    }, devotees: FakeDevoteeRepository(count: 3));
    final search = find.byKey(const Key('top-search'));

    await tester.enterText(search, 'user');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('hit-/menu/users')), findsOneWidget);

    await tester.enterText(search, 'Devotee2');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await _tap(tester, 'hit-/devotees/d2');
    expect(find.byKey(const Key('quick-call')), findsOneWidget);

    await tester.enterText(search, 'Devotee3');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await _tap(tester, 'hit-/devotees?q=Devotee3');
    expect(find.byKey(const Key('devotee-d3')), findsOneWidget);
    expect(find.byKey(const Key('devotee-d1')), findsNothing);
  });

  testWidgets('devotees are a table that loads more as it scrolls', (
    tester,
  ) async {
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {
      Permission.devoteeRead,
    }, devotees: FakeDevoteeRepository(count: 60));
    await _tap(tester, 'side-/devotees');
    expect(find.byKey(const Key('devotee-table')), findsOneWidget);
    // No Edit without the permission.
    expect(find.byKey(const Key('devotee-row-edit-d1')), findsNothing);
    final rows = find.descendant(
      of: find.byKey(const Key('devotee-table')),
      matching: find.byType(ListView),
    );
    for (var i = 0; i < 12; i++) {
      await tester.drag(rows, const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('devotee-d60')), findsOneWidget);
    expect(find.byKey(const Key('devotee-more')), findsNothing);
  });

  testWidgets('filters open in a panel beside the table', (tester) async {
    _screen(tester, const Size(1366, 900));
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await _tap(tester, 'side-/devotees');
    await _tap(tester, 'devotee-filters');
    final panel = find.byKey(const Key('side-panel'));
    expect(tester.getSize(panel).width, 440);
    expect(find.byKey(const Key('devotee-search')), findsOneWidget);
  });

  testWidgets('a dashboard column opens the devotees behind it', (
    tester,
  ) async {
    _screen(tester, const Size(1366, 1600));
    await pumpSignedIn(tester, {
      Permission.devoteeRead,
      Permission.dashboardView,
    });
    expect(find.byType(ColumnChart), findsNWidgets(2));
    expect(find.byType(TotalCard), findsOneWidget);
    await _tap(tester, 'stat-male');
    expect(find.byKey(const Key('devotee-search')), findsOneWidget);
  });

  test('chart scales end on a round number', () {
    expect(ColumnChart.scaleTop(0), 4);
    expect(ColumnChart.scaleTop(7), 8);
    expect(ColumnChart.scaleTop(24), 25);
    expect(ColumnChart.scaleTop(241), 250);
    expect(ColumnChart.scaleTop(1000), 1000);
    expect(ColumnChart.scaleTop(1001), 2000);
  });

  testWidgets('opening a saved link ends on its page once signed in', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/menu/users';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final auth = FakeAuthRepository(
      profile: profileWith(permissions: {Permission.userManage}),
    );
    await pumpFullApp(tester, auth: auth);
    expect(find.byKey(const Key('email')), findsOneWidget);
    auth.emit(const AuthSnapshot(signedIn: true, accessToken: 't1'));
    await tester.pumpAndSettle();
    expect(find.text('Search by name, email or phone'), findsOneWidget);
  });

  test('a filtered list survives the browser history', () {
    const codec = RouteExtraCodec();
    const drill = DashboardDrill(
      DevoteeFilters(gender: 'male', placeId: 'p1', placeName: 'Anand'),
      'Male',
    );
    final back = codec.decode(codec.encode(drill))! as DashboardDrill;
    expect(back.title, 'Male');
    expect(back.filters.toJson(), drill.filters.toJson());
    expect(back.filters.placeName, 'Anand');
    expect(codec.decode(codec.encode('something else')), isNull);
  });

  test('a sign-in link that failed is reported', () {
    bool failed(String? url) {
      final container = ProviderContainer(
        overrides: [
          openedAtProvider.overrideWithValue(
            url == null ? null : Uri.parse(url),
          ),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        ],
      );
      addTearDown(container.dispose);
      return container.read(signInLinkFailedProvider);
    }

    expect(failed(null), isFalse);
    expect(failed('https://x.org/a/'), isFalse);
    expect(failed('https://x.org/a/?code=1'), isFalse);
    expect(failed('https://x.org/a/?error=access_denied'), isTrue);
  });

  test('sign-in returns to the site without the current page', () {
    for (final url in [
      'https://x.github.io/loyabhagat/#/devotees/1',
      'https://x.github.io/loyabhagat/?code=abc#/home',
      'https://x.github.io/loyabhagat/index.html',
    ]) {
      expect(siteAddress(Uri.parse(url)), 'https://x.github.io/loyabhagat/');
    }
  });
}
