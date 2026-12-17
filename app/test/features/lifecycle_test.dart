import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/lifecycle/lifecycle_models.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_lifecycle.dart';
import '../support/pump.dart';

const _reader = {Permission.devoteeRead, Permission.devoteeUpdate};

Finder get _body => find
    .descendant(
      of: find.byType(ListView).last,
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _body);
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

/// Signs in, opens Kanu's profile. Returns the fakes.
Future<(FakeDevoteeRepository, FakeLifecycleRepository)> _openProfile(
  WidgetTester tester,
  void Function(FakeLifecycleRepository) setUp, {
  bool deceased = false,
}) async {
  final devotees = FakeDevoteeRepository()..add('1', 'Kanu', 'Shah');
  final lifecycle = FakeLifecycleRepository(devotees: devotees);
  setUp(lifecycle);
  await pumpSignedIn(tester, _reader, devotees: devotees, lifecycle: lifecycle);
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
  if (deceased) {
    await tester.tap(find.byKey(const Key('devotee-filter-deceased')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Kanu Shah'));
  await tester.pumpAndSettle();
  return (devotees, lifecycle);
}

void main() {
  testWidgets('a user without the rights sees no lifecycle or admin parts', (
    tester,
  ) async {
    await _openProfile(tester, (_) {});
    await _scrollTo(tester, find.text('Branch'));
    await tester.drag(_body, const Offset(0, -2000));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('life-status-section')), findsNothing);
    expect(find.byKey(const Key('life-mark-deceased')), findsNothing);
    expect(find.byKey(const Key('admin-section')), findsNothing);
  });

  testWidgets('marks a devotee deceased after a confirmation', (tester) async {
    final (devotees, lifecycle) = await _openProfile(
      tester,
      (l) => l.canMarkDeceased = true,
    );
    await _scrollTo(tester, find.byKey(const Key('life-mark-deceased')));
    await tester.tap(find.byKey(const Key('life-mark-deceased')));
    await tester.pumpAndSettle();

    // The date of death is required.
    await tester.tap(find.byKey(const Key('deceased-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Please choose the date of death.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('deceased-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deceased-approximate')));
    await tester.enterText(
      find.byKey(const Key('deceased-place')),
      'Ahmedabad',
    );
    await tester.tap(find.byKey(const Key('deceased-submit')));
    await tester.pumpAndSettle();

    // The confirmation explains the login is switched off; cancelling saves nothing.
    expect(find.text('Mark Kanu Shah as deceased?'), findsOneWidget);
    expect(
      find.text(
        'Their login will be switched off. Only an Admin can undo this.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(lifecycle.calls.where((c) => c.startsWith('deceased:')), isEmpty);

    await tester.tap(find.byKey(const Key('deceased-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deceased-confirm')));
    await tester.pumpAndSettle();

    final today = isoDate(DateTime.now());
    expect(lifecycle.calls, contains('deceased:1:$today:true:Ahmedabad:null'));
    expect(find.text('Marked as deceased.'), findsOneWidget);
    expect(find.byKey(const Key('life-mark-deceased')), findsNothing);
    await _scrollTo(tester, find.byKey(const Key('life-death')));
    expect(find.textContaining('(approximate)'), findsWidgets);

    await tester.drag(_body, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devotee-deceased-badge')), findsOneWidget);
    expect(devotees.details['1']!.lifeStatus, 'deceased');
  });

  testWidgets('deceased devotees are left out of the list unless asked for', (
    tester,
  ) async {
    final devotees = FakeDevoteeRepository()
      ..add('1', 'Kanu', 'Shah')
      ..add('2', 'Mira', 'Shah')
      ..setLifeStatus('1', 'deceased');
    await pumpSignedIn(tester, _reader, devotees: devotees);
    await tester.tap(find.text('Devotees'));
    await tester.pumpAndSettle();

    expect(find.text('Kanu Shah'), findsNothing);
    expect(find.text('Mira Shah'), findsOneWidget);
    await tester.tap(find.byKey(const Key('devotee-filter-deceased')));
    await tester.pumpAndSettle();
    expect(find.text('Kanu Shah'), findsOneWidget);
    expect(find.byKey(const Key('devotee-deceased-1')), findsOneWidget);
  });

  testWidgets('an admin restores a devotee marked deceased by mistake', (
    tester,
  ) async {
    final (devotees, lifecycle) = await _openProfile(tester, (l) {
      l.canRestore = true;
      l.deaths['1'] = DeathInfo(dateOfDeath: DateTime(2026, 11, 1));
      l.devotees!.setLifeStatus('1', 'deceased');
    }, deceased: true);
    await _scrollTo(tester, find.byKey(const Key('life-restore')));
    await tester.tap(find.byKey(const Key('life-restore')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason')), 'Wrong person');
    await tester.tap(find.byKey(const Key('reason-submit')));
    await tester.pumpAndSettle();

    expect(lifecycle.calls, contains('restore:1:Wrong person'));
    expect(devotees.details['1']!.lifeStatus, 'alive');
    expect(find.byKey(const Key('life-restore')), findsNothing);
    await _scrollTo(tester, find.byKey(const Key('life-history')));
    await tester.tap(find.byKey(const Key('life-history')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Wrong person'), findsOneWidget);
  });

  testWidgets('changes the association status with a reason', (tester) async {
    final (_, lifecycle) = await _openProfile(tester, (l) {
      l
        ..canSeeAssociation = true
        ..canSetAssociation = true;
    });
    await _scrollTo(tester, find.byKey(const Key('association-change')));
    expect(find.text('The devotee never sees this section.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('association-change')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('association-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Please choose the new status.'), findsOneWidget);
    expect(find.text('Please give a reason.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('association-new-status')));
    await tester.pumpAndSettle();
    // The current status is not offered.
    expect(find.byKey(const Key('association-option-active')), findsNothing);
    await tester.tap(
      find.byKey(const Key('association-option-temporarily_away')).last,
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('association-reason')),
      'Working in Dubai',
    );
    await tester.tap(find.byKey(const Key('association-submit')));
    await tester.pumpAndSettle();

    expect(
      lifecycle.calls,
      contains('association:1:temporarily_away:Working in Dubai:null'),
    );
    expect(find.text('Association status changed.'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('association-history')));
    expect(find.textContaining('Temporarily away'), findsWidgets);
    await tester.tap(find.byKey(const Key('association-history')));
    await tester.pumpAndSettle();
    expect(find.text('Active → Temporarily away'), findsOneWidget);
  });

  testWidgets('a status the user may see but not change has no button', (
    tester,
  ) async {
    await _openProfile(tester, (l) => l.canSeeAssociation = true);
    await _scrollTo(tester, find.byKey(const Key('association-status')));
    expect(find.byKey(const Key('association-change')), findsNothing);
  });

  testWidgets('adds and removes an admin note', (tester) async {
    final (_, lifecycle) = await _openProfile(tester, (l) {
      l
        ..canSeeNotes = true
        ..canWriteNote = true;
    });
    await _scrollTo(tester, find.byKey(const Key('admin-note-add')));
    expect(find.text('No notes yet.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin-note-add')));
    await tester.pumpAndSettle();

    // An editor cannot choose admin-only, so there is no choice to make.
    expect(find.byKey(const Key('note-visibility')), findsNothing);
    await tester.tap(find.byKey(const Key('note-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Please write the note.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('note-text')),
      'Lives with his son',
    );
    await tester.tap(find.byKey(const Key('note-submit')));
    await tester.pumpAndSettle();

    expect(
      lifecycle.calls,
      contains('note:1:general:admin_and_editor:Lives with his son'),
    );
    await _scrollTo(tester, find.text('Lives with his son'));
    await tester.tap(find.byKey(const Key('admin-note-remove-n1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason')), 'Out of date');
    await tester.tap(find.byKey(const Key('reason-submit')));
    await tester.pumpAndSettle();
    expect(lifecycle.calls, contains('remove-note:n1:Out of date'));
    expect(find.text('Lives with his son'), findsNothing);
  });

  testWidgets('an admin can mark a note admin-only', (tester) async {
    final (_, lifecycle) = await _openProfile(tester, (l) {
      l
        ..canSeeNotes = true
        ..canWriteNote = true
        ..canWriteAdminOnly = true;
    });
    await _scrollTo(tester, find.byKey(const Key('admin-note-add')));
    await tester.tap(find.byKey(const Key('admin-note-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-visibility')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('note-text')),
      'Papers checked',
    );
    await tester.tap(find.byKey(const Key('note-submit')));
    await tester.pumpAndSettle();
    expect(
      lifecycle.calls,
      contains('note:1:general:admin_only:Papers checked'),
    );
  });
}
