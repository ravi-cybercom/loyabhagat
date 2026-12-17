import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_devotees.dart';
import '../support/fake_lookups.dart';
import '../support/pump.dart';

const _read = Permission.devoteeRead;

Future<void> _openDevotees(WidgetTester tester) async {
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
}

FakeDevoteeRepository _repo() => FakeDevoteeRepository()
  ..add('1', 'Ramesh', 'Patel', mobile: '+919876543210')
  ..add('2', 'Kokila', 'Patel', gender: 'female')
  ..add('3', 'Amit', 'Shah', branchId: 'b2');

/// Taps a widget on the filter screen, scrolling to it first.
Future<void> _tapFilter(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openFilters(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('devotee-filters')));
  await tester.pumpAndSettle();
}

Future<void> _apply(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('filter-apply')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('filters combine and show as chips that can be removed', (
    tester,
  ) async {
    final repo = _repo();
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await _openDevotees(tester);
    expect(find.text('3 devotees'), findsOneWidget);

    await _openFilters(tester);
    await _tapFilter(tester, 'filter-gender-female');
    await _tapFilter(tester, 'filter-branch-b1');
    await _apply(tester);

    expect(repo.lastFilters!.toJson(), {
      'gender': 'female',
      'branch_ids': ['b1'],
    });
    expect(find.text('Kokila Patel'), findsOneWidget);
    expect(find.text('Ramesh Patel'), findsNothing);
    expect(find.text('Amit Shah'), findsNothing);
    expect(find.text('Filters (2)'), findsOneWidget);
    expect(find.byKey(const Key('devotee-active-gender')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('devotee-active-branches')),
        matching: find.text('Ahmedabad Central'),
      ),
      findsOneWidget,
    );

    // Removing the gender chip keeps the branch.
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('devotee-active-gender')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.lastFilters!.toJson(), {
      'branch_ids': ['b1'],
    });
    expect(find.text('Ramesh Patel'), findsOneWidget);
    expect(find.text('Kokila Patel'), findsOneWidget);
    expect(find.text('Amit Shah'), findsNothing);
  });

  testWidgets('the filter screen checks ages and can clear everything', (
    tester,
  ) async {
    final repo = _repo();
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await _openDevotees(tester);
    await _openFilters(tester);

    await tester.enterText(find.byKey(const Key('filter-age-min')), '40');
    await tester.enterText(find.byKey(const Key('filter-age-max')), '20');
    await _apply(tester);
    expect(find.byKey(const Key('filter-age-error')), findsOneWidget);
    expect(find.text("Age from can't be more than age to."), findsOneWidget);

    await tester.enterText(find.byKey(const Key('filter-age-max')), '200');
    await _apply(tester);
    expect(find.text('Use a number from 0 to 150.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('filter-age-max')), '60');
    await _tapFilter(tester, 'filter-blood-O+');
    await _apply(tester);
    expect(repo.lastFilters!.toJson(), {
      'age_min': 40,
      'age_max': 60,
      'blood_groups': ['O+'],
    });
    expect(find.text('Age 40 to 60'), findsOneWidget);
    expect(find.text('Blood group: O+'), findsOneWidget);

    await _openFilters(tester);
    await tester.tap(find.byKey(const Key('filter-clear')));
    await tester.pumpAndSettle();
    await _apply(tester);
    expect(repo.lastFilters!.toJson(), isEmpty);
    expect(find.text('Filters'), findsOneWidget);
  });

  testWidgets('admin-only filters show only with their permission', (
    tester,
  ) async {
    final lookups = FakeLookupsRepository()
      ..addSant('sa1', 'Swami', title: 'P.P.');
    await pumpSignedIn(tester, {_read}, devotees: _repo(), lookups: lookups);
    await _openDevotees(tester);
    await _openFilters(tester);
    expect(find.byKey(const Key('filter-archived')), findsNothing);
    expect(find.byKey(const Key('filter-category-c1')), findsNothing);
    expect(find.byKey(const Key('filter-assoc-inactive')), findsNothing);
    // Everyone with devotee.read may filter by language, Sant and seva.
    await _tapFilter(tester, 'filter-language-gu');
    await _tapFilter(tester, 'filter-sant-sa1');
    await _tapFilter(tester, 'filter-seva-s1');
    await _apply(tester);
  });

  testWidgets('an admin can filter by category, association and archive', (
    tester,
  ) async {
    final repo = _repo();
    await pumpSignedIn(tester, {
      _read,
      Permission.devoteeArchive,
      Permission.categoryRead,
      Permission.associationRead,
    }, devotees: repo);
    await _openDevotees(tester);
    await _openFilters(tester);
    await _tapFilter(tester, 'filter-life-deceased');
    await _tapFilter(tester, 'filter-archived');
    await _tapFilter(tester, 'filter-category-c2');
    await _tapFilter(tester, 'filter-assoc-inactive');
    await _apply(tester);
    expect(repo.lastFilters!.toJson(), {
      'life': 'deceased',
      'archived': true,
      'category_ids': ['c2'],
      'association': ['inactive'],
    });
    // The list's own deceased and archived chips follow the filter screen.
    final deceased = tester.widget<FilterChip>(
      find.byKey(const Key('devotee-filter-deceased')),
    );
    final archived = tester.widget<FilterChip>(
      find.byKey(const Key('devotee-filter-archived')),
    );
    expect(deceased.selected, isTrue);
    expect(archived.selected, isTrue);
  });

  testWidgets('a place can be chosen and its addresses picked', (tester) async {
    final repo = _repo();
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await _openDevotees(tester);
    await _openFilters(tester);
    await _tapFilter(tester, 'filter-place');
    await tester.enterText(find.byKey(const Key('geo-search')), 'ahm');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('geo-hit-amd')));
    await tester.pumpAndSettle();
    expect(find.text('Ahmedabad, Gujarat, India'), findsOneWidget);

    // Current home and temporary addresses are looked at until changed.
    await _tapFilter(tester, 'filter-addr-temporary');
    await _tapFilter(tester, 'filter-away-true');
    await _apply(tester);
    expect(repo.lastFilters!.toJson(), {
      'geo_unit_id': 'amd',
      'address_types': ['current_residential'],
      'living_away': true,
    });
    expect(find.byKey(const Key('devotee-active-place')), findsOneWidget);
    expect(find.text('Ahmedabad, Gujarat, India'), findsOneWidget);
    expect(find.text('Living away'), findsOneWidget);
  });

  testWidgets('searches can be saved, applied and deleted', (tester) async {
    final repo = _repo()
      ..saved.add(
        const SavedFilter(
          id: 'sf1',
          name: 'Surat ladies',
          filters: DevoteeFilters(
            gender: 'female',
            placeId: 'srt',
            branchIds: {'b2'},
          ),
        ),
      );
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await _openDevotees(tester);

    // Nothing to save yet.
    await tester.tap(find.byKey(const Key('devotee-saved')));
    await tester.pumpAndSettle();
    expect(find.text('Surat ladies'), findsOneWidget);
    await tester.tap(find.byKey(const Key('saved-filter-save')));
    await tester.pumpAndSettle();
    expect(find.text('Type a search or set a filter first.'), findsOneWidget);
    // Let the message go before using the sheet again.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Apply the saved one; the place name is looked up.
    await tester.tap(find.byKey(const Key('devotee-saved')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saved-filter-sf1')));
    await tester.pumpAndSettle();
    expect(repo.lastFilters!.toJson(), {
      'gender': 'female',
      'branch_ids': ['b2'],
      'geo_unit_id': 'srt',
    });
    expect(find.text('Surat, Gujarat, India'), findsOneWidget);
    expect(find.text('Filters (3)'), findsOneWidget);

    // Save a new one with text and a filter.
    await tester.enterText(find.byKey(const Key('devotee-search')), 'shah');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('devotee-saved')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saved-filter-save')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('saved-filter-name')),
      'Surat ladies',
    );
    await tester.tap(find.byKey(const Key('saved-filter-confirm')));
    await tester.pumpAndSettle();
    // The name is taken.
    expect(
      find.text('You already have a saved filter with that name.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('devotee-saved')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saved-filter-save')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('saved-filter-name')),
      'Surat Shah ladies',
    );
    await tester.tap(find.byKey(const Key('saved-filter-confirm')));
    await tester.pumpAndSettle();
    expect(
      repo.calls,
      contains(
        'saveFilter:Surat Shah ladies:'
        '{"q":"shah","gender":"female","branch_ids":["b2"],'
        '"geo_unit_id":"srt"}',
      ),
    );
    expect(repo.saved.map((s) => s.name), [
      'Surat ladies',
      'Surat Shah ladies',
    ]);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Delete the first one.
    await tester.tap(find.byKey(const Key('devotee-saved')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saved-filter-delete-sf1')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('deleteSavedFilter:sf1'));
    expect(find.byKey(const Key('saved-filter-sf1')), findsNothing);
    expect(find.text('Surat Shah ladies'), findsOneWidget);
  });

  testWidgets('paging follows the cursor and keeps the total', (tester) async {
    final repo = FakeDevoteeRepository(count: 120);
    await pumpSignedIn(tester, {_read}, devotees: repo);
    await _openDevotees(tester);
    expect(find.text('120 devotees'), findsOneWidget);

    for (final start in [50, 100]) {
      final more = find.byKey(const Key('devotee-more'));
      await tester.scrollUntilVisible(
        more,
        500,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(repo.calls, contains('find:{}:$start'));
    }
    expect(find.byKey(const Key('devotee-more')), findsNothing);
    await tester.fling(
      find.byType(ListView).last,
      const Offset(0, 20000),
      5000,
    );
    await tester.pumpAndSettle();
    expect(find.text('120 devotees'), findsOneWidget);
  });
}
