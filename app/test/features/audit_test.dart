import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_audit.dart';
import '../support/fake_devotees.dart';
import '../support/pump.dart';

Future<void> openMenuItem(WidgetTester tester, String key) async {
  await tester.tap(find.text('Menu'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(Key(key)), 200);
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the menu shows the log and settings only with permission', (
    tester,
  ) async {
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-activity')), findsNothing);
    expect(find.byKey(const Key('menu-settings')), findsNothing);
  });

  group('Activity log (ADM-09)', () {
    testWidgets('lists entries and shows what changed', (tester) async {
      tallScreen(tester);
      final audit = FakeAuditRepository(
        entries: [
          entry(1, action: 'login', table: null, devoteeName: null, diff: {}),
          entry(2),
        ],
      );
      await pumpSignedIn(tester, {Permission.auditRead}, audit: audit);
      await openMenuItem(tester, 'menu-activity');

      expect(find.byKey(const Key('activity-log')), findsOneWidget);
      expect(find.text('Changed: Devotee'), findsOneWidget);
      expect(find.text('Signed in'), findsOneWidget);
      expect(find.textContaining('Ravi Patel · LB-0002'), findsOneWidget);
      expect(find.textContaining('Occupation'), findsOneWidget);

      await tester.tap(find.byKey(const Key('audit-entry-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('audit-entry-sheet')), findsOneWidget);
      expect(find.text('Farmer  →  Teacher'), findsOneWidget);

      // Narrow the log to the person who made the change.
      await tester.tap(find.byKey(const Key('audit-only-person')));
      await tester.pumpAndSettle();
      expect(audit.listCalls.last.actorId, 'u-admin');
      expect(find.byKey(const Key('audit-filters')), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // filter badge
    });

    testWidgets('loads older entries page by page', (tester) async {
      tallScreen(tester);
      final audit = FakeAuditRepository(
        entries: [for (var i = 1; i <= 8; i++) entry(i)],
        pageSize: 5,
      );
      await pumpSignedIn(tester, {Permission.auditRead}, audit: audit);
      await openMenuItem(tester, 'menu-activity');
      expect(audit.listCalls, hasLength(1));
      expect(find.byKey(const Key('audit-entry-4')), findsOneWidget);
      expect(find.byKey(const Key('audit-entry-3')), findsNothing);

      await tester.tap(find.byKey(const Key('audit-more')));
      await tester.pumpAndSettle();
      expect(audit.listCalls, hasLength(2));
      expect(find.byKey(const Key('audit-more')), findsNothing);
      expect(find.byKey(const Key('audit-entry-1')), findsOneWidget);
    });

    testWidgets('filters by action and says when nothing matches', (
      tester,
    ) async {
      tallScreen(tester);
      final audit = FakeAuditRepository(entries: [entry(1), entry(2)]);
      await pumpSignedIn(tester, {Permission.auditRead}, audit: audit);
      await openMenuItem(tester, 'menu-activity');

      await tester.tap(find.byKey(const Key('audit-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('audit-filter-action')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Removed').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('audit-filter-show')));
      await tester.pumpAndSettle();

      expect(audit.listCalls.last.action, 'delete');
      expect(find.text('Nothing matches these filters.'), findsOneWidget);

      // Clear brings everything back.
      await tester.tap(find.byKey(const Key('audit-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('audit-filter-clear')));
      await tester.pumpAndSettle();
      expect(audit.listCalls.last.toJson(), isEmpty);
      expect(find.byKey(const Key('audit-entry-2')), findsOneWidget);
    });

    testWidgets('shows the error with a retry', (tester) async {
      final audit = FakeAuditRepository()..error = Exception('offline');
      await pumpSignedIn(tester, {Permission.auditRead}, audit: audit);
      await openMenuItem(tester, 'menu-activity');
      expect(find.textContaining('offline'), findsOneWidget);
      audit.error = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing has been recorded yet.'), findsOneWidget);
    });
  });

  group('Devotee history (DEV-12)', () {
    testWidgets('opens from the profile with permission', (tester) async {
      final devotees = FakeDevoteeRepository()..add('1', 'Ravi', 'Patel');
      final audit = FakeAuditRepository(
        entries: [
          entry(5, devoteeId: '1'),
          entry(6, devoteeId: 'someone-else'),
        ],
      );
      await pumpSignedIn(
        tester,
        {Permission.devoteeRead, Permission.devoteeHistoryRead},
        devotees: devotees,
        audit: audit,
      );
      await tester.tap(find.text('Devotees'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Patel'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('devotee-history')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('devotee-history')), findsWidgets);
      expect(audit.historyCalls, ['1']);
      expect(find.byKey(const Key('audit-entry-5')), findsOneWidget);
      expect(find.byKey(const Key('audit-entry-6')), findsNothing);
    });

    testWidgets('has no history button without permission', (tester) async {
      final devotees = FakeDevoteeRepository()..add('1', 'Ravi', 'Patel');
      await pumpSignedIn(tester, {Permission.devoteeRead}, devotees: devotees);
      await tester.tap(find.text('Devotees'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Patel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('devotee-history')), findsNothing);
    });

    testWidgets('says when nothing is recorded', (tester) async {
      final devotees = FakeDevoteeRepository()..add('1', 'Ravi', 'Patel');
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeHistoryRead,
      }, devotees: devotees);
      await tester.tap(find.text('Devotees'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Patel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('devotee-history')));
      await tester.pumpAndSettle();
      expect(find.text('No changes recorded yet.'), findsOneWidget);
    });
  });

  group('App settings (ADM-10)', () {
    testWidgets('turns registration off and moves the map start', (
      tester,
    ) async {
      tallScreen(tester);
      final settings = FakeSettingsRepository();
      await pumpSignedIn(tester, {
        Permission.settingsManage,
      }, settings: settings);
      await openMenuItem(tester, 'menu-settings');

      await tester.tap(find.byKey(const Key('set-registration')));
      await tester.pumpAndSettle();
      expect(settings.registrationOpen, isFalse);
      expect(find.text('Saved'), findsOneWidget);

      await tester.tap(find.byKey(const Key('set-map-start')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('set-map-zoom')), '30');
      await tester.tap(find.byKey(const Key('set-map-save')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a number in range.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('set-map-lat')), '23.02');
      await tester.enterText(find.byKey(const Key('set-map-lng')), '72.57');
      await tester.enterText(find.byKey(const Key('set-map-zoom')), '9');
      await tester.tap(find.byKey(const Key('set-map-save')));
      await tester.pumpAndSettle();
      expect(settings.mapStart.centre.latitude, 23.02);
      expect(settings.mapStart.zoom, 9);
      expect(find.text('23.0200, 72.5700 at zoom 9.0'), findsOneWidget);
    });

    testWidgets('publishes a new consent version', (tester) async {
      tallScreen(tester);
      final settings = FakeSettingsRepository();
      await pumpSignedIn(tester, {
        Permission.settingsManage,
      }, settings: settings);
      await openMenuItem(tester, 'menu-settings');
      expect(find.text('In use'), findsOneWidget);
      expect(find.textContaining('3 people agreed'), findsOneWidget);

      await tester.tap(find.byKey(const Key('set-consent-new')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('set-consent-version')),
        'bad version!',
      );
      await tester.enterText(find.byKey(const Key('set-consent-en')), 'short');
      await tester.tap(find.byKey(const Key('set-consent-publish')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Use up to 40 letters, numbers, dots, dashes or underscores.',
        ),
        findsOneWidget,
      );
      expect(find.text('Write between 20 and 4,000 characters.'), findsWidgets);
      expect(settings.published, isEmpty);

      await tester.enterText(
        find.byKey(const Key('set-consent-version')),
        '2027-01-v2',
      );
      await tester.enterText(
        find.byKey(const Key('set-consent-en')),
        'I agree to the new wording about my details.',
      );
      await tester.enterText(
        find.byKey(const Key('set-consent-gu')),
        'હું મારી વિગતો વિશેના નવા લખાણ માટે સંમત છું.',
      );
      await tester.tap(find.byKey(const Key('set-consent-publish')));
      await tester.pumpAndSettle();
      expect(settings.published, ['2027-01-v2']);
      expect(find.text('Published'), findsOneWidget);
      expect(find.byKey(const Key('set-consent-2027-01-v2')), findsOneWidget);
      expect(find.text('In use'), findsOneWidget);
    });
  });

  group('Registration uses the settings', () {
    testWidgets('a closed registration shows a message, not the form', (
      tester,
    ) async {
      await pumpSignedIn(
        tester,
        const {},
        settings: FakeSettingsRepository(registrationOpen: false),
      );
      await tester.tap(find.byKey(const Key('reg-start')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reg-closed')), findsOneWidget);
      expect(find.byKey(const Key('reg-submit')), findsNothing);
    });

    testWidgets('the form shows the consent text in force', (tester) async {
      tester.view.physicalSize = const Size(900, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpSignedIn(tester, const {}, settings: FakeSettingsRepository());
      await tester.tap(find.byKey(const Key('reg-start')));
      await tester.pumpAndSettle();
      expect(find.text(sampleConsent), findsOneWidget);
    });
  });
}
