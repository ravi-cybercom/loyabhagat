import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/devotee/devotee_models.dart';

void main() {
  group('normalizePhone matches the database', () {
    test('Indian mobile numbers get +91', () {
      expect(normalizePhone('98765 43210'), '+919876543210');
      expect(normalizePhone('098765-43210'), '+919876543210');
      expect(normalizePhone('919876543210'), '+919876543210');
      expect(normalizePhone('+91 (98765) 43210'), '+919876543210');
      expect(normalizePhone('0091 98765 43210'), '+919876543210');
    });
    test('landline with trunk zero', () {
      expect(normalizePhone('079 2658 1234'), '+917926581234');
    });
    test('foreign numbers keep their code', () {
      expect(normalizePhone('+1 415 555 0100'), '+14155550100');
    });
    test('rubbish is rejected', () {
      expect(normalizePhone('12345'), isNull);
      expect(normalizePhone('abc'), isNull);
      expect(normalizePhone('+0123456789'), isNull);
    });
  });

  test('formatPhone groups Indian numbers', () {
    expect(formatPhone('+919876543210'), '+91 98765 43210');
    expect(formatPhone('+14155550100'), '+14155550100');
  });

  test('DevoteeDetail reads devotee_get', () {
    final d = DevoteeDetail.fromJson({
      'id': 'x',
      'devotee_code': 'LB-000001',
      'first_name': 'Ramesh',
      'surname': 'Patel',
      'full_name': 'Ramesh Patel',
      'gender': 'male',
      'date_of_birth': '1980-05-01',
      'dob_is_approximate': true,
      'age': 46,
      'joined_sansthan_on': '2001-01-01',
      'years_associated': 25,
      'life_status': 'alive',
      'record_status': 'active',
      'contacts': [
        {
          'id': 'c1',
          'type': 'mobile',
          'value': '+919876543210',
          'is_whatsapp': true,
          'is_primary': true,
          'verification_status': 'unverified',
        },
      ],
      'languages': ['gu', 'hi'],
      'vehicles': [
        {'type': 'car', 'count': 1},
      ],
      'branch': {
        'assignment_id': 'a',
        'branch_id': 'b1',
        'code': 'AMD',
        'name': 'Ahmedabad',
        'name_gu': null,
        'valid_from': '2020-01-01',
      },
      'branch_history': [],
      'can_edit': true,
      'can_archive': false,
    });
    expect(d.age, 46);
    expect(d.personal.dateOfBirth, DateTime(1980, 5, 1));
    expect(d.personal.dobIsApproximate, isTrue);
    expect(d.personal.contacts.single.isWhatsapp, isTrue);
    expect(d.personal.vehicles, {VehicleType.car: 1});
    expect(d.branch!.name, 'Ahmedabad');
    expect(d.canEdit, isTrue);
  });

  test('DevoteeDraft.toJson sends dates and drops empty vehicles', () {
    final json = DevoteeDraft(
      firstName: 'A',
      surname: 'B',
      gender: 'female',
      dateOfBirth: DateTime(1990, 2, 3),
      vehicles: const {VehicleType.car: 0, VehicleType.bike: 2},
      branchId: 'b1',
    ).toJson();
    expect(json['date_of_birth'], '1990-02-03');
    expect(json['vehicles'], [
      {'type': 'bike', 'count': 2},
    ]);
    expect(json['branch_id'], 'b1');
    expect(const DevoteeDraft().toJson().containsKey('branch_id'), isFalse);
  });
}
