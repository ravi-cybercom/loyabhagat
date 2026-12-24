import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/router.dart';
import 'package:loya_bhagat/app/theme.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/shared/register_number.dart';
import 'package:loya_bhagat/shared/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_family.dart';
import '../support/fake_requests.dart';
import '../support/pump.dart';

const _staff = {
  Permission.devoteeRead,
  Permission.devoteeCreate,
  Permission.devoteeUpdate,
  Permission.familyRead,
  Permission.familyManage,
  Permission.dashboardView,
  Permission.settingsManage,
  Permission.registrationReview,
  Permission.changeRequestReview,
  Permission.relationshipTypeManage,
};

Finder _key(String key) => find.byKey(Key(key));

void main() {
  // The app's own font: the test font's letters are twice as wide.
  setUpAll(() async {
    final loader = FontLoader('Mukta Vaani');
    for (final weight in const ['Regular', 'Medium', 'SemiBold']) {
      loader.addFont(rootBundle.load('assets/fonts/MuktaVaani-$weight.ttf'));
    }
    await loader.load();
  });

  group('Leaving a form', () {
    Future<void> openForm(WidgetTester tester, {required bool typed}) async {
      await pumpSignedIn(tester, _staff);
      await tester.tap(find.text('Devotees').last);
      await tester.pumpAndSettle();
      await tester.tap(_key('devotee-add'));
      await tester.pumpAndSettle();
      if (typed) await tester.enterText(_key('devotee-first'), 'Meena');
      await tester.pumpAndSettle();
    }

    testWidgets('back asks first when something was typed', (tester) async {
      await openForm(tester, typed: true);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Meena'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(_key('devotee-first'), findsNothing);
    });

    testWidgets('another tab asks too', (tester) async {
      await openForm(tester, typed: true);
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(_key('devotee-first'), findsNothing);
    });

    testWidgets('an untouched form closes without a question', (tester) async {
      await openForm(tester, typed: false);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsNothing);
      expect(_key('devotee-first'), findsNothing);
    });
  });

  testWidgets('families past the first hundred can be loaded', (tester) async {
    final family = FakeFamilyRepository();
    for (var i = 1; i <= 105; i++) {
      family.addFamily('Family $i');
    }
    await pumpSignedIn(tester, _staff, family: family);
    await tester.tap(find.text('Families').last);
    await tester.pumpAndSettle();
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.byType(LoadMoreButton),
      800,
      scrollable: list,
      maxScrolls: 200,
    );
    await tester.tap(find.byType(LoadMoreButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Family 105'),
      400,
      scrollable: list,
    );
    expect(find.byType(LoadMoreButton), findsNothing);
  });

  testWidgets('the men and women bar is drawn on the dashboard', (
    tester,
  ) async {
    await pumpSignedIn(tester, _staff);
    final bar = find.descendant(
      of: _key('stat-total'),
      matching: find.byType(ColoredBox),
    );
    expect(bar, findsNWidgets(2));
    expect(tester.getSize(bar.first).height, 6);
  });

  testWidgets('a register number grows once with the text size', (
    tester,
  ) async {
    Future<double> height(double scale) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const Center(child: RegisterLine(code: 'LB-000001')),
          ),
        ),
      );
      final box = tester.renderObject<RenderBox>(find.byType(RegisterNumber));
      final top = box.localToGlobal(Offset.zero);
      return box.localToGlobal(Offset(0, box.size.height)).dy - top.dy;
    }

    final normal = await height(1);
    expect(await height(2) / normal, closeTo(2, 0.15));
  });

  testWidgets('a registration needs a real mobile number', (tester) async {
    final requests = FakeRequestRepository();
    await pumpSignedIn(tester, const {}, requests: requests);
    await tester.tap(_key('reg-start'));
    await tester.pumpAndSettle();
    final mobile = _key('reg-mobile');
    await tester.scrollUntilVisible(
      mobile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(mobile, '12345');
    await tester.tap(_key('reg-submit'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      mobile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(requests.calls, isEmpty);
  });

  // Large text on a small phone, in Gujarati: nothing may run off the edge.
  // An overflow fails the test by itself.
  for (final route in const [
    '/home',
    '/devotees',
    '/devotees/1',
    '/devotees/new',
    '/families',
    '/menu',
    '/menu/settings',
    '/menu/registrations',
    '/menu/relationships',
  ]) {
    testWidgets('$route fits a small phone with large text', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 640);
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..localesTestValue = [const Locale('gu')];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpSignedIn(
        tester,
        _staff,
        devotees: FakeDevoteeRepository()
          ..add('1', 'Ramesh', 'Patel', mobile: '+919876500001'),
      );
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
          .read(routerProvider)
          .go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
