import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/map/map_models.dart';
import 'package:loya_bhagat/core/map/map_point.dart';

import '../support/fake_devotees.dart';
import '../support/fake_map.dart';
import '../support/fake_photos.dart';
import '../support/pump.dart';

const mapUser = {
  Permission.devoteeRead,
  Permission.mapView,
  Permission.locationViewCoordinates,
};

/// Opens the Map tab and waits past the short pause before each request.
Future<void> openMap(WidgetTester tester) async {
  await tester.tap(find.text('Map').last);
  await tester.pumpAndSettle();
  await settleRequest(tester);
}

Future<void> settleRequest(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

final twoPins = MapPointsResult(
  total: 2,
  pins: [
    pin('a1'),
    pin('a2', devotee: 'd2', type: AddressType.temporary),
  ],
);

void main() {
  testWidgets('map asks for the area on screen and shows the pins', (
    tester,
  ) async {
    final map = FakeMapRepository(result: twoPins);
    await pumpSignedIn(tester, mapUser, map: map);
    await openMap(tester);

    expect(map.requests, hasLength(1));
    expect(map.requests.single.$1, fakeBounds);
    expect(map.requests.single.$2.isEmpty, isTrue);
    expect(find.text('2 pins'), findsOneWidget);
    expect(find.byKey(const Key('fake-pin-a1')), findsOneWidget);
    expect(find.byKey(const Key('fake-pin-a2')), findsOneWidget);
    // Legend: the two types drawn by default, and the map credits.
    final legend = find.byKey(const Key('map-legend'));
    expect(
      find.descendant(of: legend, matching: find.text('Current home')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Temporary')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Business')),
      findsNothing,
    );
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
  });

  testWidgets('too many pins come as groups with a zoom-in hint', (
    tester,
  ) async {
    final map = FakeMapRepository(
      result: const MapPointsResult(
        total: 120,
        clusters: [
          MapCluster(count: 100, point: MapPoint(23, 72.5)),
          MapCluster(count: 20, point: MapPoint(21.2, 72.8)),
        ],
      ),
    )..zoomedResult = MapPointsResult(total: 1, pins: [pin('a9')]);
    await pumpSignedIn(tester, mapUser, map: map);
    await openMap(tester);

    expect(
      find.text('120 addresses here. Zoom in to see each one.'),
      findsOneWidget,
    );
    expect(find.text('group 100'), findsOneWidget);

    await tester.tap(find.byKey(const Key('fake-map-zoom')));
    await settleRequest(tester);
    expect(map.requests.last.$1, fakeZoomedBounds);
    expect(find.text('1 pin'), findsOneWidget);
    expect(find.text('group 100'), findsNothing);
    expect(find.byKey(const Key('fake-pin-a9')), findsOneWidget);
  });

  testWidgets('an empty area says so', (tester) async {
    await pumpSignedIn(tester, mapUser, map: FakeMapRepository());
    await openMap(tester);
    expect(find.text('No pins here with these filters'), findsOneWidget);
  });

  testWidgets('a failed request shows the reason and Try again', (
    tester,
  ) async {
    final map = FakeMapRepository(result: twoPins)
      ..pointsError = const AppException(
        'you may not see locations on the map',
        code: '42501',
      );
    await pumpSignedIn(tester, mapUser, map: map);
    await openMap(tester);
    expect(find.byKey(const Key('map-error')), findsOneWidget);
    expect(find.text('you may not see locations on the map'), findsOneWidget);

    map.pointsError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('2 pins'), findsOneWidget);
  });

  testWidgets('filters choose which pins to draw, without a place', (
    tester,
  ) async {
    final map = FakeMapRepository(result: twoPins);
    await pumpSignedIn(tester, mapUser, map: map);
    await openMap(tester);

    await tester.tap(find.byKey(const Key('map-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Which pins to show'), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-addr-business')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter-apply')));
    await tester.pumpAndSettle();

    final f = map.requests.last.$2;
    expect(f.addressTypes, {'current_residential', 'temporary', 'business'});
    expect(f.toJson(forMap: true)['address_types'], [
      'business',
      'current_residential',
      'temporary',
    ]);
    final badge = find.descendant(
      of: find.byKey(const Key('map-filters')),
      matching: find.text('1'),
    );
    expect(badge, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('map-legend')),
        matching: find.text('Business'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the devotee list still asks for a place before address types', (
    tester,
  ) async {
    await pumpSignedIn(tester, mapUser, devotees: FakeDevoteeRepository());
    await tester.tap(find.text('Devotees'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('devotee-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Which pins to show'), findsNothing);
    expect(find.byKey(const Key('filter-addr-business')), findsNothing);
  });

  testWidgets('tapping a pin opens its summary card', (tester) async {
    final photos = FakePhotoRepository();
    final map = FakeMapRepository(
      result: twoPins,
      cards: {'a2': sampleCard(id: 'a2')},
    );
    await pumpSignedIn(
      tester,
      mapUser,
      map: map,
      photos: photos,
      devotees: FakeDevoteeRepository(count: 1),
    );
    await openMap(tester);

    await tester.tap(find.byKey(const Key('fake-pin-a2')));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('map-card'));
    expect(card, findsOneWidget);
    Finder inCard(String text) =>
        find.descendant(of: card, matching: find.textContaining(text));
    expect(inCard('Kokila Patel'), findsOneWidget);
    expect(inCard('LB-00001'), findsOneWidget);
    expect(inCard('41 yrs'), findsOneWidget);
    expect(inCard('12 Shanti Nagar'), findsOneWidget);
    expect(inCard('Andheri, Mumbai'), findsOneWidget);
    expect(inCard('Ahmedabad Branch'), findsOneWidget);
    expect(inCard('Temporarily away'), findsOneWidget);
    expect(inCard('Sevak'), findsOneWidget);
    expect(inCard('Why: Work'), findsOneWidget);
    expect(inCard('+91 98000 00001'), findsNWidgets(2));
    expect(find.byKey(const Key('map-card-navigate')), findsOneWidget);
    expect(find.byKey(const Key('map-card-call')), findsOneWidget);
    expect(find.byKey(const Key('map-card-whatsapp')), findsOneWidget);
    // The photo is asked for only because the card says it may be seen.
    expect(photos.calls, contains('thumbs:1'));

    await tester.tap(find.byKey(const Key('map-card-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-card')), findsNothing);
    expect(find.text('Devotee1 Patel'), findsWidgets);
  });

  testWidgets('a card without restricted fields hides them', (tester) async {
    final photos = FakePhotoRepository();
    final map = FakeMapRepository(
      result: twoPins,
      cards: {
        'a1': sampleCard(
          canViewPhoto: false,
          category: null,
          association: null,
          addressType: 'current_residential',
        ),
      },
    );
    // Map permissions without the devotee list: no "Open the record".
    await pumpSignedIn(
      tester,
      {Permission.mapView, Permission.locationViewCoordinates},
      map: map,
      photos: photos,
    );
    await openMap(tester);
    await tester.tap(find.byKey(const Key('fake-pin-a1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('map-card')), findsOneWidget);
    expect(find.byKey(const Key('map-card-category')), findsNothing);
    expect(find.byKey(const Key('map-card-association')), findsNothing);
    expect(find.byKey(const Key('map-card-open')), findsNothing);
    expect(find.byKey(const Key('map-card-navigate')), findsOneWidget);
    expect(photos.calls.where((c) => c.startsWith('thumbs')), isEmpty);
  });

  testWidgets('a pin that is no longer visible shows the reason', (
    tester,
  ) async {
    await pumpSignedIn(
      tester,
      mapUser,
      map: FakeMapRepository(result: twoPins),
    );
    await openMap(tester);
    await tester.tap(find.byKey(const Key('fake-pin-a1')));
    await tester.pumpAndSettle();
    expect(find.text('that pin is not on your map'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('map permission alone does not show the map tab', (tester) async {
    await pumpSignedIn(tester, {Permission.devoteeRead, Permission.mapView});
    expect(find.text('Map'), findsNothing);
  });
}
