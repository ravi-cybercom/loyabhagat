import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/family/family_models.dart';
import 'package:loya_bhagat/core/family/relative_draft.dart';

RelationshipType _type(String code, String kind) => RelationshipType(
  id: 'id-$code',
  code: code,
  labelEn: code,
  kind: kind,
  sortOrder: 1,
  isActive: true,
  isSystem: true,
);

RelativeDraft _new(String code, String kind) => RelativeDraft.added(
  _type(code, kind),
  const DevoteeDraft(firstName: 'A', surname: 'B', gender: 'male'),
);

void main() {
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
    final added = _new('father', 'parent').toJson();
    expect(added['type_id'], 'id-father');
    expect((added['devotee'] as Map)['first_name'], 'A');
    final known = RelativeDraft.existing(
      _type('sister', 'sibling'),
      const DevoteeSummary(
        id: 's',
        code: 'LB',
        fullName: 'Priya',
        gender: 'female',
      ),
    );
    expect(known.toJson(), {'type_id': 'id-sister', 'devotee_id': 's'});
  });
}
