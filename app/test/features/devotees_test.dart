import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/pump.dart';

const _read = Permission.devoteeRead;

Future<void> openDevotees(WidgetTester tester) async {
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
}

/// The scrolling body of the screen on top.
Finder get _list {
  final form = find.byKey(const Key('devotee-form-scroll'));
  return find
      .descendant(
        of: form.evaluate().isEmpty ? find.byType(ListView).last : form,
        matching: find.byType(Scrollable),
      )
      .first;
}

/// Scrolls [target] into the middle of the screen, clear of the tab bar.
Future<void> scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _list);
  await tester.pumpAndSettle();
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists devotees and searches', (tester) async {
    final repo = FakeDevoteeRepository()
      ..add('1', 'Ramesh', 'Patel', mobile: '+919876543210')
      ..add('2', 'Suresh', 'Shah');
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await openDevotees(tester);

    expect(find.text('Ramesh Patel'), findsOneWidget);
    expect(find.text('Suresh Shah'), findsOneWidget);
    expect(find.textContaining('+91 98765 43210'), findsOneWidget);
    expect(find.text('2 devotees'), findsOneWidget);
    // No add button without devotee.create.
    expect(find.byKey(const Key('devotee-add')), findsNothing);
    // No archived filter without devotee.archive.
    expect(find.byKey(const Key('devotee-filter-archived')), findsNothing);

    await tester.enterText(find.byKey(const Key('devotee-search')), 'sur');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Ramesh Patel'), findsNothing);
    expect(find.text('Suresh Shah'), findsOneWidget);
    expect(repo.calls, contains('find:{"q":"sur"}:0'));
  });

  testWidgets('loads more pages', (tester) async {
    final repo = FakeDevoteeRepository(count: 55);
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await openDevotees(tester);
    expect(find.text('55 devotees'), findsOneWidget);

    final more = find.byKey(const Key('devotee-more'));
    await scrollTo(tester, more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('find:{}:50'));
    expect(more, findsNothing);
  });

  testWidgets('profile shows details, contacts and branch', (tester) async {
    final repo = FakeDevoteeRepository()
      ..canEdit = false
      ..add('1', 'Ramesh', 'Patel', mobile: '+919876543210');
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await openDevotees(tester);
    await tester.tap(find.text('Ramesh Patel'));
    await tester.pumpAndSettle();

    expect(find.text('LB-000001'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);
    expect(find.text('Ahmedabad Central'), findsOneWidget);
    // A read-only user sees no edit, branch change or archive.
    expect(find.byKey(const Key('devotee-edit')), findsNothing);
    expect(find.byKey(const Key('devotee-change-branch')), findsNothing);
    expect(find.byKey(const Key('devotee-more-actions')), findsNothing);
  });

  testWidgets('adds a devotee', (tester) async {
    final repo = FakeDevoteeRepository();
    await pumpSignedIn(tester, {
      _read,
      Permission.devoteeCreate,
    }, devotees: repo);
    await openDevotees(tester);
    await tester.tap(find.byKey(const Key('devotee-add')));
    await tester.pumpAndSettle();

    // Saving empty shows the problems and saves nothing.
    await tester.tap(find.byKey(const Key('devotee-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devotee-form-error')), findsOneWidget);
    expect(repo.calls, isNot(contains('create')));

    await tester.enterText(find.byKey(const Key('devotee-first')), 'Meena');
    await tester.enterText(find.byKey(const Key('devotee-surname')), 'Desai');
    await scrollTo(tester, find.byKey(const Key('devotee-gender')));
    await tester.tap(find.text('Female'));
    await scrollTo(tester, find.byKey(const Key('contact-value-0')));
    await tester.enterText(
      find.byKey(const Key('contact-value-0')),
      '98765 11111',
    );
    await tester.tap(find.byKey(const Key('contact-whatsapp-0')));
    await scrollTo(tester, find.byKey(const Key('devotee-branch-select')));
    await tester.tap(find.byKey(const Key('devotee-branch-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Surat').last);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('language-gu')));
    await tester.tap(find.byKey(const Key('language-gu')));
    await scrollTo(tester, find.byKey(const Key('vehicle-bike-add')));
    await tester.tap(find.byKey(const Key('vehicle-bike-add')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('devotee-save')));
    await tester.pumpAndSettle();

    final saved = repo.lastSaved!;
    expect(saved.firstName, 'Meena');
    expect(saved.gender, 'female');
    expect(saved.branchId, 'b2');
    expect(saved.languages, ['gu']);
    expect(saved.vehicles, {VehicleType.bike: 1});
    final phone = saved.contacts.single;
    expect(phone.value, '+919876511111');
    expect(phone.isPrimary, isTrue);
    expect(phone.isWhatsapp, isTrue);
    // Lands on the new profile.
    expect(find.text('LB-00n100'), findsOneWidget);
  });

  testWidgets('a bad phone number blocks saving', (tester) async {
    final repo = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
    await pumpSignedIn(tester, {
      _read,
      Permission.devoteeUpdate,
    }, devotees: repo);
    await openDevotees(tester);
    await tester.tap(find.text('Ramesh Patel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('devotee-edit')));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.byKey(const Key('contact-value-0')));
    await tester.enterText(find.byKey(const Key('contact-value-0')), '12345');
    await tester.tap(find.byKey(const Key('devotee-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid phone number.'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('update')), isEmpty);
  });

  testWidgets('edits a devotee', (tester) async {
    final repo = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
    await pumpSignedIn(tester, {
      _read,
      Permission.devoteeUpdate,
    }, devotees: repo);
    await openDevotees(tester);
    await tester.tap(find.text('Ramesh Patel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('devotee-edit')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('devotee-first')),
      'Rameshbhai',
    );
    await tester.tap(find.byKey(const Key('devotee-save')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('update:1'));
    expect(repo.lastSaved!.branchId, isNull);
    expect(find.text('Rameshbhai Patel'), findsOneWidget);
  });

  testWidgets('changes branch with a reason', (tester) async {
    final repo = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
    await pumpSignedIn(tester, {
      _read,
      Permission.devoteeUpdate,
    }, devotees: repo);
    await openDevotees(tester);
    await tester.tap(find.text('Ramesh Patel'));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.byKey(const Key('devotee-change-branch')));
    await tester.tap(find.byKey(const Key('devotee-change-branch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('branch-change-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Surat').last);
    await tester.pumpAndSettle();

    // A reason is required.
    await tester.tap(find.byKey(const Key('branch-change-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Please give a reason.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('branch-change-reason')),
      'Moved house',
    );
    await tester.tap(find.byKey(const Key('branch-change-submit')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('branch:1:b2:Moved house'));
    expect(find.text('Branch changed.'), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('devotee-branch-history')));
    expect(find.text('Surat'), findsOneWidget);
  });

  testWidgets('archives and restores', (tester) async {
    final repo = FakeDevoteeRepository()
      ..canArchive = true
      ..add('1', 'Ramesh', 'Patel');
    await pumpSignedIn(tester, {
      _read,
      Permission.devoteeUpdate,
      Permission.devoteeArchive,
    }, devotees: repo);
    await openDevotees(tester);
    expect(find.byKey(const Key('devotee-filter-archived')), findsOneWidget);
    await tester.tap(find.text('Ramesh Patel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('devotee-more-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('devotee-archive')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason')), 'Duplicate entry');
    await tester.tap(find.byKey(const Key('reason-submit')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('archive:1:Duplicate entry'));
    expect(find.byKey(const Key('devotee-archived-badge')), findsOneWidget);
    // An archived record cannot be edited until it is restored.
    expect(find.byKey(const Key('devotee-edit')), findsNothing);

    await tester.tap(find.byKey(const Key('devotee-more-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('devotee-restore')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('restore:1'));
    expect(find.byKey(const Key('devotee-edit')), findsOneWidget);
  });
}
