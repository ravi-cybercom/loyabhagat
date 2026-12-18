import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';

void main() {
  test('empty filters send nothing', () {
    const f = DevoteeFilters();
    expect(f.toJson(), isEmpty);
    expect(f.isEmpty, isTrue);
    expect(f.screenCount, 0);
  });

  test('toJson sends only what is set, sorted', () {
    const f = DevoteeFilters(
      query: '  ramesh ',
      life: LifeFilter.any,
      archived: true,
      gender: 'female',
      ageMin: 20,
      ageMax: 40,
      branchIds: {'b2', 'b1'},
      placeId: 'amd',
      placeName: 'Ahmedabad',
      addressTypes: {'temporary'},
      livingAway: false,
      bloodGroups: {'O+'},
      languages: {'hi', 'gu'},
      santIds: {'s1'},
      sevaTypeIds: {'v1'},
      categoryIds: {'c1'},
      association: {'inactive'},
      familyId: 'f1',
      familyName: 'Patel family',
    );
    expect(f.toJson(), {
      'q': 'ramesh',
      'life': 'any',
      'archived': true,
      'gender': 'female',
      'age_min': 20,
      'age_max': 40,
      'branch_ids': ['b1', 'b2'],
      'geo_unit_id': 'amd',
      'address_types': ['temporary'],
      'living_away': false,
      'blood_groups': ['O+'],
      'languages': ['gu', 'hi'],
      'sant_ids': ['s1'],
      'seva_type_ids': ['v1'],
      'category_ids': ['c1'],
      'association': ['inactive'],
      'family_id': 'f1',
    });
    expect(f.screenCount, 12);
  });

  test('address types go only with a place', () {
    const f = DevoteeFilters(addressTypes: {'business'});
    expect(f.toJson().containsKey('address_types'), isFalse);
  });

  test('fromJson reads what toJson wrote', () {
    const f = DevoteeFilters(
      query: 'shah',
      life: LifeFilter.deceased,
      gender: 'male',
      ageMax: 30,
      branchIds: {'b1'},
      placeId: 'srt',
      addressTypes: {'current_residential', 'permanent'},
      livingAway: true,
      languages: {'gu'},
    );
    final back = DevoteeFilters.fromJson(f.toJson());
    expect(back.toJson(), f.toJson());
    expect(back.life, LifeFilter.deceased);
    expect(back.placeName, isNull);
  });

  test('copyWith can clear nullable filters', () {
    const f = DevoteeFilters(gender: 'male', ageMin: 10, placeId: 'amd');
    final g = f.copyWith(gender: null, ageMin: null);
    expect(g.gender, isNull);
    expect(g.ageMin, isNull);
    expect(g.placeId, 'amd');
    expect(f.copyWith(query: 'x').gender, 'male');
  });

  test('onlyListChoices keeps the text, deceased and archived choices', () {
    const f = DevoteeFilters(
      query: 'a',
      life: LifeFilter.any,
      archived: true,
      gender: 'male',
      languages: {'gu'},
    );
    expect(f.onlyListChoices().toJson(), {
      'q': 'a',
      'life': 'any',
      'archived': true,
    });
  });

  test('find page and saved filter parse from the database', () {
    final page = DevoteeFindPage.fromJson({
      'rows': [
        {
          'id': 'd1',
          'devotee_code': 'LB-000001',
          'full_name': 'Ramesh Patel',
          'full_name_gu': 'રમેશ પટેલ',
          'gender': 'male',
          'age': 50,
          'branch_id': 'b1',
          'branch_name': 'Ahmedabad Central',
          'branch_name_gu': 'અમદાવાદ સેન્ટ્રલ',
          'primary_mobile': '+919825011111',
          'place': 'Maninagar',
          'place_gu': 'મણિનગર',
          'living_away': true,
          'life_status': 'alive',
          'record_status': 'active',
        },
      ],
      'next': {'s': 'patel', 'f': 'ramesh', 'id': 'd1'},
      'total': 7,
      'filters': <String, dynamic>{},
    });
    expect(page.items.single.place, 'Maninagar');
    expect(page.items.single.placeGu, 'મણિનગર');
    expect(page.items.single.branchNameGu, 'અમદાવાદ સેન્ટ્રલ');
    expect(page.items.single.livingAway, isTrue);
    expect(page.next, {'s': 'patel', 'f': 'ramesh', 'id': 'd1'});
    expect(page.total, 7);

    final last = DevoteeFindPage.fromJson({'rows': <Object>[], 'next': null});
    expect(last.next, isNull);
    expect(last.total, isNull);

    final saved = SavedFilter.fromJson({
      'id': 'sf1',
      'name': 'Young Patels',
      'filters': {'q': 'patel', 'age_max': 25},
    });
    expect(saved.name, 'Young Patels');
    expect(saved.filters.query, 'patel');
    expect(saved.filters.ageMax, 25);
  });

  test('ownership and outside home city (M13)', () {
    final f = const DevoteeFilters().copyWith(
      ownership: {'rented', 'owned'},
      outsideHomeCity: false,
    );
    expect(f.toJson(), {
      'ownership': ['owned', 'rented'],
      'outside_home_city': false,
    });
    expect(f.screenCount, 2);
    // The map does not use them, so they are not sent there.
    expect(f.toJson(forMap: true), isEmpty);
    final back = DevoteeFilters.fromJson(f.toJson());
    expect(back.ownership, {'owned', 'rented'});
    expect(back.outsideHomeCity, isFalse);
    expect(f.copyWith(outsideHomeCity: null).outsideHomeCity, isNull);
  });
}
