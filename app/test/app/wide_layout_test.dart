import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/menu_tools.dart';
import 'package:loya_bhagat/app/route_extra.dart';
import 'package:loya_bhagat/core/auth/auth_providers.dart';
import 'package:loya_bhagat/core/auth/auth_repository.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/auth/supabase_auth_repository.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';
import 'package:loya_bhagat/features/dashboard/dashboard_charts.dart';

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

  testWidgets('the side menu lists every tool of the Menu tab', (tester) async {
    _screen(tester, const Size(1366, 3000));
    await pumpSignedIn(tester, _tools);
    await tester.tap(find.byKey(const Key('side-/menu')));
    await tester.pumpAndSettle();
    final inMenu = find
        .byWidgetPredicate(
          (w) => switch (w.key) {
            ValueKey(:final String value) =>
              value.startsWith('menu-') &&
                  !{
                    'menu-areas',
                    'menu-change-password',
                    'menu-delete-account',
                    'menu-sign-out',
                  }.contains(value),
            _ => false,
          },
        )
        .evaluate()
        .length;
    expect(inMenu, _tools.length);
    expect(menuToolsFor(PermissionSet(_tools)), hasLength(inMenu));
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
