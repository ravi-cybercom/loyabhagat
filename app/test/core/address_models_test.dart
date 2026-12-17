import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/address/address_models.dart';
import 'package:loya_bhagat/core/map/map_point.dart';

Map<String, dynamic> _row(String type, {bool current = true}) => {
  'id': 'a-$type',
  'address_type': type,
  'geo_unit_id': 'g1',
  'place': 'Ahmedabad',
  'valid_from': '2020-01-01',
  'valid_to': current ? null : '2024-05-01',
};

void main() {
  test('reads an address without coordinates for an editor', () {
    final a = Address.fromJson({
      ..._row('current_residential'),
      'house_ownership': 'rented',
      'has_location': true,
      'verification_status': 'needs_correction',
      'stay_reason': 'education',
      'expected_return_date': '2027-06-01',
    });
    expect(a.type, AddressType.currentResidential);
    expect(a.ownership, HouseOwnership.rented);
    expect(a.hasLocation, isTrue);
    expect(a.point, isNull);
    expect(a.verification, VerificationStatus.needsCorrection);
    expect(a.stayReason, StayReason.education);
    expect(a.expectedReturn, DateTime(2027, 6));
    expect(a.isCurrent, isTrue);
  });

  test('reads coordinates when they are given', () {
    final a = Address.fromJson({
      ..._row('permanent'),
      'latitude': 23.02,
      'longitude': 72.57,
      'location_source': 'gps',
    });
    expect(a.point, const MapPoint(23.02, 72.57, 'gps'));
    expect(a.point!.osmUri.host, 'www.openstreetmap.org');
    expect(a.point!.osmUri.queryParameters['mlat'], '23.020000');
  });

  test('a second home or permanent address is a change, not an add', () {
    final book = AddressBook.fromJson({
      'addresses': [
        _row('current_residential'),
        _row('permanent', current: false),
        _row('temporary'),
      ],
    });
    expect(book.current.length, 2);
    expect(book.addableTypes, [
      AddressType.permanent,
      AddressType.temporary,
      AddressType.business,
    ]);
  });

  test('a draft sends only the fields its type has', () {
    const business = AddressDraft(
      type: AddressType.business,
      geoUnitId: 'g1',
      ownership: HouseOwnership.owned,
      stayReason: StayReason.business,
    );
    final j = business.toJson();
    expect(j.containsKey('house_ownership'), isFalse);
    expect(j.containsKey('stay_reason'), isFalse);
    expect(j.containsKey('latitude'), isTrue);
    expect(j.containsKey('valid_from'), isFalse);

    final temp = AddressDraft(
      type: AddressType.temporary,
      geoUnitId: 'g1',
      stayReason: StayReason.employment,
      expectedReturn: DateTime(2027, 3, 9),
      point: const MapPoint(1, 2, 'gps'),
      validFrom: DateTime(2026, 1, 5),
    ).toJson();
    expect(temp['stay_reason'], 'employment');
    expect(temp['expected_return_date'], '2027-03-09');
    expect(temp['location_source'], 'gps');
    expect(temp['valid_from'], '2026-01-05');
  });

  test('a correction without a new pin leaves the saved point out', () {
    final a = Address.fromJson({
      ..._row('current_residential'),
      'has_location': true,
      'landmark': 'Near temple',
    });
    final j = AddressDraft.fromAddress(a).toJson();
    expect(j.containsKey('latitude'), isFalse);
    expect(j['landmark'], 'Near temple');
    final moved = AddressDraft.fromAddress(
      a,
      point: const MapPoint(1, 2),
      sendPoint: true,
    ).toJson();
    expect(moved['latitude'], 1);
    expect(moved['location_source'], 'map_pin');
  });

  test('checks PIN codes', () {
    expect(isValidPostalCode('380008'), isTrue);
    expect(isValidPostalCode('SW1A 1AA'), isTrue);
    expect(isValidPostalCode('1'), isFalse);
    expect(isValidPostalCode('38#008'), isFalse);
  });
}
