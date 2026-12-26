import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/map/map_point.dart';
import 'package:loya_bhagat/features/map/location_picker_screen.dart';
import 'package:loya_bhagat/features/map/map_base_switch.dart';
import 'package:loya_bhagat/features/map/picker_map.dart';
import 'package:loya_bhagat/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_addresses.dart';
import '../support/fake_devotees.dart';
import '../support/pump.dart';

const _editor = {Permission.devoteeRead, Permission.devoteeUpdate};

/// Signs in, opens Ramesh's profile and scrolls to the addresses.
Future<void> openProfile(
  WidgetTester tester,
  FakeAddressRepository addresses, {
  Set<String> permissions = _editor,
  FakeLocationService? location,
}) async {
  final devotees = FakeDevoteeRepository()..add('1', 'Ramesh', 'Patel');
  await pumpSignedIn(
    tester,
    permissions,
    devotees: devotees,
    addresses: addresses,
    location: location,
  );
  await tester.tap(find.text('Devotees'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ramesh Patel'));
  await tester.pumpAndSettle();
  await scrollTo(tester, find.byKey(const Key('address-history')));
}

/// The scrolling body of the screen on top.
Finder get _body {
  final form = find.byKey(const Key('address-form-scroll'));
  return find
      .descendant(
        of: form.evaluate().isEmpty ? find.byType(ListView).last : form,
        matching: find.byType(Scrollable),
      )
      .first;
}

Future<void> scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _body);
  await tester.pumpAndSettle();
  unawaited(Scrollable.ensureVisible(tester.element(target), alignment: 0.5));
  await tester.pumpAndSettle();
}

Future<void> tapMenu(WidgetTester tester, String addressId, String item) async {
  await tester.tap(find.byKey(Key('address-$addressId-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(item)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an editor sees the addresses and flags but no coordinates', (
    tester,
  ) async {
    final repo = FakeAddressRepository()
      ..outsideHomeCity = true
      ..outsideBranchArea = true;
    final home = repo.seed(
      '1',
      AddressType.currentResidential,
      fullAddress: '12 Shanti Society',
      point: const MapPoint(23.0, 72.6),
    );
    repo.seed('1', AddressType.permanent, place: 'Amreli', geoUnitId: 'srt');
    await openProfile(tester, repo);

    expect(find.text('Current home'), findsOneWidget);
    expect(find.text('Permanent (native)'), findsOneWidget);
    expect(find.text('12 Shanti Society'), findsOneWidget);
    expect(find.text('Pinned on map'), findsOneWidget);
    expect(find.text('Not pinned'), findsOneWidget);
    expect(find.byKey(const Key('address-outside-home-city')), findsOneWidget);
    expect(
      find.byKey(const Key('address-outside-branch-area')),
      findsOneWidget,
    );
    // The point is saved, but this user may not see where it is.
    expect(find.byKey(Key('address-${home.id}-open-map')), findsNothing);
  });

  testWidgets('a user allowed to see coordinates can open the map', (
    tester,
  ) async {
    final repo = FakeAddressRepository()..canViewCoordinates = true;
    final home = repo.seed(
      '1',
      AddressType.currentResidential,
      point: const MapPoint(23.0, 72.6),
    );
    await openProfile(tester, repo);
    expect(find.byKey(Key('address-${home.id}-open-map')), findsOneWidget);
  });

  testWidgets('without edit rights there is no add button or menu', (
    tester,
  ) async {
    final repo = FakeAddressRepository()..canEdit = false;
    final home = repo.seed('1', AddressType.currentResidential);
    await openProfile(tester, repo);
    expect(find.byKey(const Key('address-add')), findsNothing);
    expect(find.byKey(Key('address-${home.id}-menu')), findsNothing);
  });

  testWidgets('adds a home address with a place, ownership and GPS pin', (
    tester,
  ) async {
    final repo = FakeAddressRepository();
    await openProfile(tester, repo);
    await tester.tap(find.byKey(const Key('address-add')));
    await tester.pumpAndSettle();

    // Nothing chosen yet: place and ownership are asked for.
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();
    expect(find.text('Choose the place'), findsOneWidget);
    expect(find.text('Choose who owns the house'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('add:')), isEmpty);

    await tester.tap(find.byKey(const Key('address-pick-place')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('geo-search')), 'Ahmed');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('geo-hit-amd')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('address-full')),
      '12 Shanti Society',
    );
    await scrollTo(tester, find.byKey(const Key('address-ownership-rented')));
    await tester.tap(find.byKey(const Key('address-ownership-rented')));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.byKey(const Key('address-pick-pin')));
    await tester.tap(find.byKey(const Key('address-pick-pin')));
    await tester.pumpAndSettle();
    // The map opens near the place.
    expect(repo.calls, contains('centre:amd'));
    expect(find.text('centre 23.0225,72.5714'), findsOneWidget);
    // The free satellite photos are too coarse to find a house on.
    expect(find.text('base street'), findsOneWidget);
    expect(find.text('Satellite'), findsNothing);
    await tester.tap(find.byKey(const Key('map-my-location')));
    await tester.pumpAndSettle();
    expect(find.text('centre 23.0100,72.6000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('map-save')));
    await tester.pumpAndSettle();
    expect(find.text('Pin set'), findsOneWidget);

    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('add:1:current_residential'));
    final d = repo.drafts.single;
    expect(d.geoUnitId, 'amd');
    expect(d.ownership, HouseOwnership.rented);
    expect(d.fullAddress, '12 Shanti Society');
    expect(d.point, const MapPoint(23.01, 72.6, 'gps'));
    // Back on the profile with the new address.
    expect(find.text('12 Shanti Society'), findsOneWidget);
  });

  testWidgets('a pin moved after using GPS is saved as a map pin', (
    tester,
  ) async {
    final repo = FakeAddressRepository();
    final home = repo.seed('1', AddressType.currentResidential);
    await openProfile(tester, repo);
    await tapMenu(tester, home.id, 'address-pin');

    await tester.tap(find.byKey(const Key('map-my-location')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fake-map-drag')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map-save')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('correct:${home.id}:true'));
    final d = repo.drafts.single;
    expect(d.point!.source, 'map_pin');
    expect(d.point!.latitude, closeTo(23.011, 0.0001));
    // The rest of the address is sent unchanged.
    expect(d.geoUnitId, 'amd');
    expect(d.ownership, HouseOwnership.owned);
    expect(find.text('Pinned on map'), findsOneWidget);
  });

  testWidgets('sharp satellite photos can be used to place the pin', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pickerMapBuilderProvider.overrideWithValue(fakePickerMap),
          satelliteShowsHousesProvider.overrideWithValue(true),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LocationPickerScreen(initial: MapPoint(23.0225, 72.5714)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Satellite'));
    await tester.pumpAndSettle();
    expect(find.text('base satellite'), findsOneWidget);
    expect(find.text('centre 23.0225,72.5714'), findsOneWidget);
  });

  testWidgets('says so when location is off', (tester) async {
    final repo = FakeAddressRepository();
    final home = repo.seed('1', AddressType.currentResidential);
    final location = FakeLocationService()
      ..failWith = const AppException('off', code: 'location_off');
    await openProfile(tester, repo, location: location);
    await tapMenu(tester, home.id, 'address-pin');
    await tester.tap(find.byKey(const Key('map-my-location')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Location is turned off on this phone. Turn it on and try again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a move keeps the old address in the history', (tester) async {
    final repo = FakeAddressRepository();
    final home = repo.seed(
      '1',
      AddressType.currentResidential,
      fullAddress: '12 Shanti Society',
    );
    await openProfile(tester, repo);
    await tapMenu(tester, home.id, 'address-change');

    await tester.enterText(
      find.byKey(const Key('address-full')),
      '4 Lake View, Andheri',
    );
    await scrollTo(tester, find.byKey(const Key('address-reason')));
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('address-form-error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('address-reason')),
      'New job in Mumbai',
    );
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('change:${home.id}:New job in Mumbai'));
    expect(find.text('4 Lake View, Andheri'), findsOneWidget);
    expect(find.text('12 Shanti Society'), findsNothing);

    await scrollTo(tester, find.byKey(const Key('address-history')));
    await tester.tap(find.byKey(const Key('address-history')));
    await tester.pumpAndSettle();
    expect(find.text('12 Shanti Society'), findsOneWidget);
    expect(find.textContaining('New job in Mumbai'), findsOneWidget);
  });

  testWidgets('a correction leaves an unseen pin alone', (tester) async {
    final repo = FakeAddressRepository();
    final home = repo.seed(
      '1',
      AddressType.currentResidential,
      fullAddress: '12 Shanti Socity',
      point: const MapPoint(23.0, 72.6),
    );
    await openProfile(tester, repo);
    await tapMenu(tester, home.id, 'address-correct');

    expect(find.text('Pin set'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('address-full')),
      '12 Shanti Society',
    );
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('correct:${home.id}:false'));
    expect(repo.drafts.single.toJson().containsKey('latitude'), isFalse);
    expect(repo.points[home.id], const MapPoint(23.0, 72.6));
    expect(find.text('12 Shanti Society'), findsOneWidget);
  });

  testWidgets('ends a temporary address with a reason', (tester) async {
    final repo = FakeAddressRepository();
    final hostel = repo.seed(
      '1',
      AddressType.temporary,
      fullAddress: 'Room 4, College hostel',
    );
    await openProfile(tester, repo);
    await tapMenu(tester, hostel.id, 'address-end');

    await tester.enterText(find.byKey(const Key('reason')), 'Studies over');
    await tester.tap(find.byKey(const Key('reason-submit')));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('end:${hostel.id}:Studies over'));
    expect(find.text('Room 4, College hostel'), findsNothing);
    expect(find.text('Address ended.'), findsOneWidget);
  });

  testWidgets('a home address offers a move, not an end', (tester) async {
    final repo = FakeAddressRepository();
    final home = repo.seed('1', AddressType.currentResidential);
    await openProfile(tester, repo);
    await tester.tap(find.byKey(Key('address-${home.id}-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('address-change')), findsOneWidget);
    expect(find.byKey(const Key('address-end')), findsNothing);
  });
}
