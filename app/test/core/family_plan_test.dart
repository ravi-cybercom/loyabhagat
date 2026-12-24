import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/family/family_models.dart';
import 'package:loya_bhagat/core/family/family_plan.dart';

RelationshipType _type(String code, String kind) => RelationshipType(
  id: 'id-$code',
  code: code,
  labelEn: code,
  kind: kind,
  sortOrder: 1,
  isActive: true,
  isSystem: true,
);

Membership _in(String family, {String type = 'birth', bool main = true}) =>
    Membership(
      membershipId: 'm-$family',
      familyId: family,
      familyCode: family,
      familyName: family,
      membershipType: type,
      isPrimary: main,
      inScope: true,
    );

RelativeDraft _known(String code, String kind, List<Membership> families) =>
    RelativeDraft.existing(
      _type(code, kind),
      DevoteeSummary(id: code, code: 'LB', fullName: code, gender: 'male'),
      families: families,
    );

RelativeDraft _new(String code, String kind) => RelativeDraft.added(
  _type(code, kind),
  const DevoteeDraft(firstName: 'A', surname: 'B', gender: 'male'),
);

void main() {
  test('new people alone suggest a new family', () {
    expect(suggestedFamily([_new('father', 'parent')], 'male'), isNull);
    expect(suggestedFamily([], 'male'), isNull);
  });

  test('a wife goes to her husband\'s family, a man to his parents\'', () {
    final relatives = [
      _known('father', 'parent', [_in('patel')]),
      _known('spouse', 'spouse', [_in('shah')]),
    ];
    expect(suggestedFamily(relatives, 'female')!.familyId, 'shah');
    expect(suggestedFamily(relatives, 'male')!.familyId, 'patel');
  });

  test('a married sister counts by her birth family', () {
    final sister = _known('sister', 'sibling', [
      _in('shah', type: 'marriage'),
      _in('patel', main: false),
    ]);
    expect(suggestedFamily([sister], 'male')!.familyId, 'patel');
  });

  test('says when relatives can be linked to each other', () {
    final father = _new('father', 'parent');
    final sister = _new('sister', 'sibling');
    expect(canLinkTogether([father]), isFalse);
    expect(canLinkTogether([father, sister]), isTrue);
    expect(
      canLinkTogether([_new('wife', 'spouse'), _new('son', 'child')]),
      isTrue,
    );
    expect(canLinkTogether([father, _new('wife', 'spouse')]), isFalse);
  });

  test('sends what the server takes', () {
    final json = FamilyPlan(
      newFamilyName: 'Patel family',
      linkRelatives: true,
      relatives: [
        _new('father', 'parent'),
        _known('sister', 'sibling', const []),
      ],
    ).toJson();
    expect(json['family_id'], isNull);
    expect(json['new_family_name'], 'Patel family');
    final relatives = json['relatives'] as List;
    expect((relatives[0] as Map)['type_id'], 'id-father');
    expect(((relatives[0] as Map)['devotee'] as Map)['first_name'], 'A');
    expect(relatives[1], {'type_id': 'id-sister', 'devotee_id': 'sister'});
  });
}
