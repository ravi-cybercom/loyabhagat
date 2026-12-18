import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';

import '../support/fake_dashboard.dart';
import '../support/fake_devotees.dart';
import '../support/pump.dart';

const admin = {
  Permission.dashboardView,
  Permission.devoteeRead,
  Permission.associationRead,
  Permission.categoryRead,
  Permission.registrationReview,
};

const editor = {Permission.dashboardView, Permission.devoteeRead};

/// The dashboard builds lazily, so scroll until [target] is built.
/// It starts from the top each time.
Future<void> reveal(WidgetTester tester, Finder target) async {
  final scrollable = find
      .descendant(
        of: find.byKey(const Key('dashboard')),
        matching: find.byType(Scrollable),
      )
      .first;
  if (target.evaluate().isEmpty) {
    await tester.drag(scrollable, const Offset(0, 20000));
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(target, 300, scrollable: scrollable);
  await tester.pumpAndSettle();
}

/// A tall screen, so every part is built at once.
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

String value(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key('stat-$key-value'))).data!;

Future<void> tapStat(WidgetTester tester, String key) async {
  await reveal(tester, find.byKey(Key('stat-$key')));
  await tester.tap(find.byKey(Key('stat-$key')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('staff see the counts on the Home tab', (tester) async {
    final dashboard = FakeDashboardRepository();
    await pumpSignedIn(tester, admin, dashboard: dashboard);

    expect(find.byKey(const Key('dashboard')), findsOneWidget);
    expect(dashboard.requests, hasLength(1));
    expect(dashboard.requests.single.isEmpty, isTrue);
    expect(value(tester, 'total'), '1,234');
    expect(value(tester, 'male'), '600');
    expect(value(tester, 'female'), '634');
    expect(value(tester, 'families'), '400');
    await reveal(tester, find.byKey(const Key('stat-pending')));
    expect(value(tester, 'deceased'), '12');
    expect(value(tester, 'pending'), '7');
    await reveal(tester, find.byKey(const Key('stat-temporarily_away')));
    expect(value(tester, 'active'), '1,100');
    expect(value(tester, 'inactive'), '80');
    expect(value(tester, 'temporarily_away'), '30');
    await reveal(tester, find.byKey(const Key('stat-temporary')));
    expect(value(tester, 'owned'), '700');
    expect(value(tester, 'rented'), '300');
    expect(value(tester, 'outside'), '55');
    expect(value(tester, 'temporary'), '40');
    for (final chart in [
      'gender',
      'age',
      'branch',
      'city',
      'category',
      'seva',
      'sant',
      'trend',
    ]) {
      await reveal(tester, find.byKey(Key('chart-$chart')));
    }
  });

  testWidgets('an Editor sees no admin-only parts', (tester) async {
    tallScreen(tester);
    final dashboard = FakeDashboardRepository(
      result: sampleStats(admin: false),
    );
    await pumpSignedIn(tester, editor, dashboard: dashboard);

    expect(find.byKey(const Key('chart-sant')), findsOneWidget);
    expect(find.byKey(const Key('stat-pending')), findsNothing);
    expect(find.byKey(const Key('stat-active')), findsNothing);
    expect(find.byKey(const Key('chart-category')), findsNothing);
    expect(find.byKey(const Key('stat-owned')), findsOneWidget);
  });

  testWidgets('tapping a count opens the devotees behind it', (tester) async {
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, admin, devotees: devotees);

    await tapStat(tester, 'female');
    expect(find.text('Female'), findsWidgets);
    expect(devotees.lastFilters!.gender, 'female');
    expect(devotees.lastFilters!.life, LifeFilter.alive);
    expect(find.byKey(const Key('devotee-active-gender')), findsOneWidget);
  });

  testWidgets('association counts open living devotees only', (tester) async {
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, admin, devotees: devotees);

    // Living and deceased together on the dashboard.
    await tester.tap(find.byKey(const Key('dash-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter-life-any')));
    await tester.tap(find.byKey(const Key('filter-apply')));
    await tester.pumpAndSettle();

    await tapStat(tester, 'inactive');
    expect(devotees.lastFilters!.association, {'inactive'});
    expect(devotees.lastFilters!.life, LifeFilter.alive);
  });

  testWidgets('home counts open their filters', (tester) async {
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, admin, devotees: devotees);

    await tapStat(tester, 'rented');
    expect(devotees.lastFilters!.ownership, {'rented'});
    expect(find.byKey(const Key('devotee-active-ownership')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapStat(tester, 'outside');
    expect(devotees.lastFilters!.outsideHomeCity, isTrue);
    expect(find.byKey(const Key('devotee-active-outside')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapStat(tester, 'temporary');
    expect(devotees.lastFilters!.livingAway, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapStat(tester, 'deceased');
    expect(devotees.lastFilters!.life, LifeFilter.deceased);
  });

  testWidgets('tapping a bar opens the devotees behind it', (tester) async {
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, admin, devotees: devotees);

    Future<void> tapBar(String key) async {
      await reveal(tester, find.byKey(Key('bar-$key')));
      await tester.tap(find.byKey(Key('bar-$key')));
      await tester.pumpAndSettle();
    }

    await tapBar('branch-b2');
    expect(devotees.lastFilters!.branchIds, {'b2'});
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapBar('city-c1');
    expect(devotees.lastFilters!.placeId, 'c1');
    expect(devotees.lastFilters!.addressTypes, {'current_residential'});
    expect(find.text('Ahmedabad'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapBar('age-61+');
    expect(devotees.lastFilters!.ageMin, 61);
    expect(devotees.lastFilters!.ageMax, isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapBar('seva-s1');
    expect(devotees.lastFilters!.sevaTypeIds, {'s1'});
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Devotees without a date of birth have no list to open.
    devotees.lastFilters = null;
    await tapBar('age-unknown');
    expect(devotees.lastFilters, isNull);
    expect(find.byKey(const Key('dashboard')), findsOneWidget);
  });

  testWidgets('a drill keeps the dashboard filters', (tester) async {
    tallScreen(tester);
    final dashboard = FakeDashboardRepository();
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, admin, dashboard: dashboard, devotees: devotees);

    await tester.tap(find.byKey(const Key('dash-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter-gender-female')));
    await tester.tap(find.byKey(const Key('filter-ownership-rented')));
    await tester.tap(find.byKey(const Key('filter-outside-true')));
    await tester.tap(find.byKey(const Key('filter-apply')));
    await tester.pumpAndSettle();

    expect(dashboard.requests.last.toJson(), {
      'gender': 'female',
      'ownership': ['rented'],
      'outside_home_city': true,
    });
    expect(find.text('Filters (3)'), findsOneWidget);

    await tapStat(tester, 'total');
    expect(devotees.lastFilters!.toJson(), dashboard.requests.last.toJson());
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dash-clear')));
    await tester.pumpAndSettle();
    expect(dashboard.requests.last.isEmpty, isTrue);
  });

  testWidgets('a chart opens full screen with every bar', (tester) async {
    final dashboard = FakeDashboardRepository(result: sampleStats(branches: 8));
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, admin, dashboard: dashboard, devotees: devotees);

    await reveal(tester, find.byKey(const Key('chart-branch-more')));
    expect(find.byKey(const Key('bar-branch-b5')), findsOneWidget);
    expect(find.byKey(const Key('bar-branch-b6')), findsNothing);
    await tester.tap(find.byKey(const Key('chart-branch-more')));
    await tester.pumpAndSettle();

    expect(find.text('By branch'), findsOneWidget);
    expect(find.byKey(const Key('bar-branch-b8')), findsOneWidget);
    await tester.tap(find.byKey(const Key('bar-branch-b8')));
    await tester.pumpAndSettle();
    expect(devotees.lastFilters!.branchIds, {'b8'});
    expect(find.text('Branch 8'), findsWidgets);
  });

  testWidgets('without devotee access the counts do not open lists', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository();
    await pumpSignedIn(tester, const {
      Permission.dashboardView,
    }, devotees: devotees);
    await tester.tap(find.byKey(const Key('stat-female')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard')), findsOneWidget);
    expect(devotees.lastFilters, isNull);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    final dashboard = FakeDashboardRepository(error: Exception('offline'));
    await pumpSignedIn(tester, admin, dashboard: dashboard);
    expect(find.byKey(const Key('dash-retry')), findsOneWidget);

    dashboard.error = null;
    await tester.tap(find.byKey(const Key('dash-retry')));
    await tester.pumpAndSettle();
    expect(value(tester, 'total'), '1,234');
  });

  testWidgets('staff without the dashboard see a short note', (tester) async {
    await pumpSignedIn(tester, const {Permission.devoteeRead});
    expect(find.byKey(const Key('dashboard')), findsNothing);
    expect(
      find.text('Use the tabs below to get to your work.'),
      findsOneWidget,
    );
  });
}
