import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/family/family_models.dart';

Map<String, dynamic> _person(
  String id,
  String name, {
  bool inScope = true,
  String gender = 'male',
  Map<String, dynamic>? address,
}) => {
  'id': id,
  'devotee_code': 'D-$id',
  'full_name': name,
  'gender': gender,
  'life_status': 'alive',
  'record_status': 'active',
  'branch_name': 'Surat',
  'branch_name_gu': 'સુરત',
  'in_scope': inScope,
  'current_address': ?address,
};

void main() {
  test('reads a devotee\'s families, relatives and history', () {
    final f = DevoteeFamily.fromJson({
      'memberships': [
        {
          'membership_id': 'm1',
          'family_id': 'f1',
          'family_code': 'FAM-00001',
          'family_name': 'Patel family',
          'membership_type': 'member',
          'is_primary': false,
          'valid_from': '2001-01-01',
          'valid_to': '2026-05-01',
          'end_reason': 'Marriage',
          'in_scope': true,
        },
        {
          'membership_id': 'm2',
          'family_id': 'f2',
          'family_code': 'FAM-00002',
          'family_name': 'Shah family',
          'membership_type': 'spouse',
          'is_primary': true,
          'valid_from': '2026-05-01',
          'in_scope': true,
        },
      ],
      'relationships': [
        {
          'relationship_id': 'r1',
          'code': 'husband',
          'kind': 'spouse',
          'label_en': 'Husband',
          'valid_from': '2026-05-01',
          'person': _person('5', 'Amit Shah'),
        },
      ],
      'derived': [
        {
          'code': 'father_in_law',
          'label_en': 'Father-in-law',
          'via_name': 'Amit Shah',
          'person': _person('6', 'Mohan Shah', inScope: false),
        },
      ],
      'history': [
        {
          'relationship_id': 'r0',
          'code': 'brother',
          'kind': 'sibling',
          'label_en': 'Brother',
          'valid_to': '2026-01-01',
          'end_kind': 'mistake',
          'end_reason': 'Wrong person',
          'person': _person('7', 'Ravi'),
        },
      ],
      'can_manage': true,
    });
    expect(f.currentFamilies.map((m) => m.familyId), ['f2']);
    expect(f.pastFamilies.single.endReason, 'Marriage');
    expect(f.spouse?.person.fullName, 'Amit Shah');
    expect(f.derived.single.person.inScope, isFalse);
    expect(f.derived.single.person.branch('gu'), 'સુરત');
    expect(f.history.single.endKind, 'mistake');
    expect(f.canManage, isTrue);
    expect(f.isEmpty, isFalse);
    expect(DevoteeFamily.fromJson(const {}).isEmpty, isTrue);
  });

  test('reads a family seen from one member', () {
    final d = FamilyDetail.fromJson({
      'id': 'f1',
      'family_code': 'FAM-00001',
      'family_name': 'Patel family',
      'head_devotee_id': '1',
      'for_devotee_id': '3',
      'can_manage': false,
      'members': [
        {
          'membership_id': 'm1',
          'membership_type': 'head',
          'is_primary': true,
          'person': _person(
            '1',
            'Ramesh Patel',
            address: {'full_address': '12 Shanti Nagar', 'place': 'Surat'},
          ),
          'relation': {'code': 'father', 'label_en': 'Father'},
        },
        {
          'membership_id': 'm3',
          'membership_type': 'member',
          'is_primary': true,
          'person': _person('3', 'Priya Patel', gender: 'female'),
          'relation': {'code': 'self'},
        },
        {
          'membership_id': 'm4',
          'membership_type': 'member',
          'is_primary': false,
          'person': _person('4', 'Mohan Patel', inScope: false),
          'relation': {
            'code': 'grandfather',
            'label_en': 'Grandfather',
            'derived': true,
            'via_name': 'Ramesh Patel',
          },
        },
      ],
    });
    expect(d.head?.person.fullName, 'Ramesh Patel');
    expect(
      d.members.first.person.currentAddress?.text('en'),
      '12 Shanti Nagar, Surat',
    );
    expect(d.members[1].relation!.isSelf, isTrue);
    final grand = d.members[2].relation!;
    expect(grand.derived, isTrue);
    expect(grand.label('en'), 'Grandfather');
    expect(grand.via('en'), 'Ramesh Patel');
    expect(d.history, isEmpty);
  });

  test('a relationship type fits the gender it is for', () {
    final father = RelationshipType.fromJson({
      'id': 't1',
      'code': 'father',
      'label_en': 'Father',
      'from_gender': 'male',
      'is_system': true,
    });
    expect(father.fitsGender('male'), isTrue);
    expect(father.fitsGender('female'), isFalse);
    expect(father.isSystem, isTrue);
    expect(father.isActive, isTrue);
  });
}
