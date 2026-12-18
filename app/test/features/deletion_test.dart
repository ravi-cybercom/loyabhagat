import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/deletion/deletion_models.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_deletion.dart';
import '../support/fake_devotees.dart';
import '../support/pump.dart';
import 'audit_test.dart' show openMenuItem, tallScreen;

void main() {
  testWidgets('everyone can find delete my account, only Admins the queue', (
    tester,
  ) async {
    tallScreen(tester);
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-delete-account')), findsOneWidget);
    expect(find.byKey(const Key('menu-deletions')), findsNothing);
  });

  group('Delete my account (DEV-14)', () {
    testWidgets('asks, confirms and then shows the request', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository();
      await pumpSignedIn(tester, {Permission.devoteeRead}, deletion: deletion);
      await openMenuItem(tester, 'menu-delete-account');
      await tester.enterText(
        find.byKey(const Key('del-reason')),
        'Moving abroad',
      );
      await tester.tap(find.byKey(const Key('del-request')));
      await tester.pumpAndSettle();
      expect(find.text('Ask to delete your account?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('del-confirm')));
      await tester.pumpAndSettle();
      expect(deletion.calls, ['request']);
      expect(deletion.lastReason, 'Moving abroad');
      expect(find.byKey(const Key('del-pending')), findsOneWidget);
      expect(find.byKey(const Key('del-request')), findsNothing);
    });

    testWidgets('cancelling the confirmation sends nothing', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository();
      await pumpSignedIn(tester, {Permission.devoteeRead}, deletion: deletion);
      await openMenuItem(tester, 'menu-delete-account');
      await tester.tap(find.byKey(const Key('del-request')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deletion.calls, isEmpty);
    });

    testWidgets('a waiting request can be withdrawn', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(
        mine: MyDeletionRequest(id: 'm', requestedAt: DateTime(2026, 12, 18)),
      );
      await pumpSignedIn(tester, {Permission.devoteeRead}, deletion: deletion);
      await openMenuItem(tester, 'menu-delete-account');
      expect(find.byKey(const Key('del-pending')), findsOneWidget);
      await tester.tap(find.byKey(const Key('del-withdraw')));
      await tester.pumpAndSettle();
      expect(deletion.calls, ['withdraw']);
      expect(find.byKey(const Key('del-request')), findsOneWidget);
    });
  });

  group('Deletion requests (ADM-15)', () {
    testWidgets('erasing needs the typed word', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(
        requests: [deletionRequest('r1')],
      );
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeErase,
      }, deletion: deletion);
      await openMenuItem(tester, 'menu-deletions');
      expect(find.byKey(const Key('del-card-r1')), findsOneWidget);
      expect(find.text('Moving abroad', findRichText: true), findsNothing);
      await tester.tap(find.byKey(const Key('del-erase-r1')));
      await tester.pumpAndSettle();
      expect(find.text('Erase these details?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('erase-submit')));
      await tester.pumpAndSettle();
      expect(deletion.calls, isEmpty);
      await tester.enterText(find.byKey(const Key('erase-word')), 'ERASE');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('erase-submit')));
      await tester.pumpAndSettle();
      expect(deletion.calls, ['review:r1:erase:']);
      expect(find.byKey(const Key('del-card-r1')), findsNothing);
      await tester.tap(find.byKey(const Key('del-tab-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('del-card-r1')), findsOneWidget);
      expect(find.textContaining('Erased'), findsOneWidget);
    });

    testWidgets('rejecting asks for a reason', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(
        requests: [deletionRequest('r1')],
      );
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeErase,
      }, deletion: deletion);
      await openMenuItem(tester, 'menu-deletions');
      await tester.tap(find.byKey(const Key('del-reject-r1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reason')), 'Spoke to him');
      await tester.tap(find.byKey(const Key('reason-submit')));
      await tester.pumpAndSettle();
      expect(deletion.calls, ['review:r1:reject:Spoke to him']);
    });

    testWidgets('sign-in only shows when there is a record and a login', (
      tester,
    ) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(
        requests: [
          deletionRequest('r1'),
          deletionRequest('r2', devoteeId: null, devoteeCode: null),
          deletionRequest('r3', hasLogin: false),
        ],
      );
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeErase,
      }, deletion: deletion);
      await openMenuItem(tester, 'menu-deletions');
      expect(find.byKey(const Key('del-keep-r1')), findsOneWidget);
      expect(find.byKey(const Key('del-keep-r2')), findsNothing);
      expect(find.byKey(const Key('del-keep-r3')), findsNothing);
      expect(find.textContaining('No devotee record'), findsOneWidget);
    });

    testWidgets('your own request has no buttons', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(
        requests: [deletionRequest('r1', isMine: true)],
      );
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeErase,
      }, deletion: deletion);
      await openMenuItem(tester, 'menu-deletions');
      expect(find.byKey(const Key('del-erase-r1')), findsNothing);
      expect(find.byKey(const Key('del-reject-r1')), findsNothing);
      expect(
        find.text(
          'This is your own request, so another administrator must decide it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('unfinished cleanup can be finished', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(
        requests: [
          deletionRequest(
            'r1',
            status: 'completed',
            outcome: 'erased',
            devoteeName: null,
            cleanupPending: true,
          ),
        ],
      );
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeErase,
      }, deletion: deletion);
      await openMenuItem(tester, 'menu-deletions');
      await tester.tap(find.byKey(const Key('del-tab-done')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('del-finish-r1')));
      await tester.pumpAndSettle();
      expect(deletion.calls, ['finish:r1']);
      expect(find.byKey(const Key('del-finish-r1')), findsNothing);
    });

    testWidgets('a failure shows the message', (tester) async {
      tallScreen(tester);
      final deletion = FakeDeletionRepository(requests: [deletionRequest('r1')])
        ..failWith = 'another Admin must decide your own request';
      await pumpSignedIn(tester, {
        Permission.devoteeRead,
        Permission.devoteeErase,
      }, deletion: deletion);
      await openMenuItem(tester, 'menu-deletions');
      await tester.tap(find.byKey(const Key('del-reject-r1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reason')), 'No');
      await tester.tap(find.byKey(const Key('reason-submit')));
      await tester.pumpAndSettle();
      expect(
        find.text('another Admin must decide your own request'),
        findsOneWidget,
      );
    });
  });

  group('Erase from the profile', () {
    testWidgets('needs a reason and the typed word', (tester) async {
      tallScreen(tester);
      final devotees = FakeDevoteeRepository()..add('1', 'Ravi', 'Patel');
      final deletion = FakeDeletionRepository();
      await pumpSignedIn(
        tester,
        {Permission.devoteeRead, Permission.devoteeErase},
        devotees: devotees,
        deletion: deletion,
      );
      await tester.tap(find.text('Devotees'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Patel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('devotee-more-actions')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('devotee-erase')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('erase-word')), 'ERASE');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('erase-submit')));
      await tester.pumpAndSettle();
      expect(deletion.calls, isEmpty);
      expect(find.text('Please give a reason.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('erase-reason')),
        'Letter of 12 Dec',
      );
      await tester.tap(find.byKey(const Key('erase-submit')));
      await tester.pumpAndSettle();
      expect(deletion.calls, ['erase:1:Letter of 12 Dec']);
      expect(
        find.text('The personal details have been erased'),
        findsOneWidget,
      );
    });

    testWidgets('is hidden without permission', (tester) async {
      final devotees = FakeDevoteeRepository()..add('1', 'Ravi', 'Patel');
      await pumpSignedIn(tester, {Permission.devoteeRead}, devotees: devotees);
      await tester.tap(find.text('Devotees'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Patel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('devotee-more-actions')), findsNothing);
      expect(find.byKey(const Key('devotee-erase')), findsNothing);
    });
  });
}
