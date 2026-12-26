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
    expect(f.spouse?.person.fullName, 'Amit Shah');
    expect(f.derived.single.person.inScope, isFalse);
    expect(f.derived.single.person.branch('gu'), 'સુરત');
    expect(f.history.single.endKind, 'mistake');
    expect(f.canManage, isTrue);
    expect(f.isEmpty, isFalse);
    expect(DevoteeFamily.fromJson(const {}).isEmpty, isTrue);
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
