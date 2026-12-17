import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/user_profile.dart';
import 'package:loya_bhagat/core/geo/geo_models.dart';

void main() {
  test('child levels skip nothing above and allow skipping below', () {
    expect(GeoLevel.country.childLevels, [
      GeoLevel.state,
      GeoLevel.district,
      GeoLevel.city,
      GeoLevel.area,
    ]);
    expect(GeoLevel.city.childLevels, [GeoLevel.area]);
    expect(GeoLevel.area.childLevels, isEmpty);
  });

  test('branch codes', () {
    expect(isValidBranchCode('amd'), isTrue);
    expect(isValidBranchCode('SRT-1'), isTrue);
    expect(isValidBranchCode('A'), isFalse);
    expect(isValidBranchCode('a b'), isFalse);
    expect(isValidBranchCode('-AB'), isFalse);
  });

  test('PIN codes are split on commas and spaces', () {
    expect(parsePostalCodes(' 380008, 380009  380010,'), [
      '380008',
      '380009',
      '380010',
    ]);
    expect(parsePostalCodes(''), isEmpty);
  });

  test('Gujarati name is used only in Gujarati and when set', () {
    expect(localName('Surat', 'સુરત', 'gu'), 'સુરત');
    expect(localName('Surat', 'સુરત', 'en'), 'Surat');
    expect(localName('Surat', null, 'gu'), 'Surat');
  });

  test('branch and coverage parse from the database', () {
    final b = Branch.fromJson({
      'id': 'b1',
      'code': 'SRT',
      'name': 'Surat Branch',
      'name_gu': null,
      'is_active': true,
      'coverage': [
        {
          'coverage_id': 'c1',
          'geo_unit_id': 'g1',
          'full_name': 'Surat, Gujarat, India',
          'full_name_gu': 'સુરત, ગુજરાત, ભારત',
          'valid_from': '2026-12-01',
        },
      ],
    });
    expect(b.coverage.single.isOpen, isTrue);
    expect(b.coverage.single.validFrom, DateTime(2026, 12));
  });

  test('profile reads areas', () {
    final p = UserProfile.fromJson({
      'user_id': 'u',
      'is_active': true,
      'roles': ['editor'],
      'permissions': ['devotee.read'],
      'global_scope': false,
      'scopes': ['Ahmedabad, Gujarat, India'],
    });
    expect(p.globalScope, isFalse);
    expect(p.scopes, ['Ahmedabad, Gujarat, India']);
  });
}
