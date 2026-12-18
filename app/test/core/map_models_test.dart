import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';
import 'package:loya_bhagat/core/lifecycle/lifecycle_models.dart';
import 'package:loya_bhagat/core/map/map_models.dart';
import 'package:loya_bhagat/features/map/map_screen.dart';

import '../support/fake_map.dart';

void main() {
  test('points mode reads pins', () {
    final r = MapPointsResult.fromJson({
      'mode': 'points',
      'total': 2,
      'points': [
        {
          'address_id': 'a1',
          'devotee_id': 'd1',
          'address_type': 'current_residential',
          'deceased': false,
          'latitude': 23.02,
          'longitude': 72.57,
        },
        {
          'address_id': 'a2',
          'devotee_id': 'd2',
          'address_type': 'temporary',
          'deceased': true,
          'latitude': 19,
          'longitude': 72,
        },
      ],
      'clusters': <Object>[],
    });
    expect(r.total, 2);
    expect(r.grouped, isFalse);
    expect(r.pins.map((p) => p.addressType), [
      AddressType.currentResidential,
      AddressType.temporary,
    ]);
    expect(r.pins[1].deceased, isTrue);
    expect(r.pins[1].point.latitude, 19.0);
  });

  test('clusters mode reads groups', () {
    final r = MapPointsResult.fromJson({
      'mode': 'clusters',
      'total': 9000,
      'points': <Object>[],
      'clusters': [
        {'count': 8000, 'latitude': 23, 'longitude': 72.5},
        {'count': 1000, 'latitude': 21.2, 'longitude': 72.8},
      ],
    });
    expect(r.grouped, isTrue);
    expect(r.clusters.map((c) => c.count), [8000, 1000]);
  });

  test('card reads every field and treats blanks as missing', () {
    final c = sampleCard();
    expect(c.fullName, 'Kokila Patel');
    expect(c.fullNameGu, 'કોકિલા પટેલ');
    expect(c.age, 41);
    expect(c.addressType, AddressType.temporary);
    expect(c.association, AssociationStatus.temporarilyAway);
    expect(c.categoryName, 'Sevak');
    expect(c.categoryNameGu, isNull);
    expect(c.landmark, isNull);
    expect(c.expectedReturn, DateTime(2027, 3, 31));
    expect(c.canViewPhoto, isTrue);
    expect(c.point.latitude, 19.1197);
  });

  test('card without restricted fields', () {
    final c = sampleCard(category: null, association: null);
    expect(c.categoryName, isNull);
    expect(c.association, isNull);
  });

  test('navigate link opens the phone map app', () {
    expect(
      sampleCard().geoUri.toString(),
      'geo:19.119700,72.846800?q=19.119700,72.846800',
    );
  });

  test('the map always sends address types; the list only with a place', () {
    const f = DevoteeFilters(addressTypes: {'business', 'permanent'});
    expect(f.toJson().containsKey('address_types'), isFalse);
    expect(f.toJson(forMap: true)['address_types'], ['business', 'permanent']);
  });

  test('filter badge counts the map choices', () {
    expect(mapFilterCount(const DevoteeFilters()), 0);
    expect(
      mapFilterCount(
        const DevoteeFilters(
          query: 'patel',
          addressTypes: {'business'},
          life: LifeFilter.any,
          gender: 'female',
        ),
      ),
      4,
    );
  });
}
