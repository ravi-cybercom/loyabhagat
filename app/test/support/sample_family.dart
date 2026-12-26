import 'package:loya_bhagat/core/family/family_tree.dart';

import 'fake_family.dart';

/// Kiran's family: both grandparents' sides, an uncle with a son, his wife
/// with her parents, a married sister and two children.
FakeFamilyRepository sampleFamily() {
  final f = FakeFamilyRepository();
  void add(String id, String name, String gender, {String life = 'alive'}) =>
      f.person(id, name, gender: gender, lifeStatus: life);
  add('gf', 'Mohanbhai Patel', 'male', life: 'deceased');
  add('gm', 'Savitaben Patel', 'female');
  add('father', 'Ramesh Mohanbhai Patel', 'male');
  add('mother', 'Kokilaben Rameshbhai Patel', 'female');
  add('mgf', 'Jayantibhai Shah', 'male');
  add('uncle', 'Suresh Patel', 'male');
  add('aunt', 'Lataben Patel', 'female');
  add('cousin', 'Dev Patel', 'male');
  add('kiran', 'Kiran Rameshbhai Patel', 'male');
  add('wife', 'Hetal Kiranbhai Patel', 'female');
  add('wfather', 'Arvind Desai', 'male');
  add('wmother', 'Minaben Desai', 'female');
  add('wbrother', 'Nikhil Desai', 'male');
  add('sister', 'Priya Amitbhai Shah', 'female');
  add('sisterh', 'Amit Shah', 'male');
  add('niece', 'Riya Shah', 'female');
  add('son', 'Aarav Patel', 'male');
  add('daughter', 'Diya Patel', 'female');
  for (final (from, type, to) in const [
    ('gf', 'husband', 'gm'),
    ('gf', 'father', 'father'),
    ('gm', 'mother', 'father'),
    ('gf', 'father', 'uncle'),
    ('gm', 'mother', 'uncle'),
    ('father', 'husband', 'mother'),
    ('mgf', 'father', 'mother'),
    ('uncle', 'husband', 'aunt'),
    ('uncle', 'father', 'cousin'),
    ('aunt', 'mother', 'cousin'),
    ('father', 'father', 'sister'),
    ('mother', 'mother', 'sister'),
    ('father', 'father', 'kiran'),
    ('mother', 'mother', 'kiran'),
    ('kiran', 'husband', 'wife'),
    ('wfather', 'husband', 'wmother'),
    ('wfather', 'father', 'wife'),
    ('wmother', 'mother', 'wife'),
    ('wfather', 'father', 'wbrother'),
    ('wmother', 'mother', 'wbrother'),
    ('sisterh', 'husband', 'sister'),
    ('sister', 'mother', 'niece'),
    ('sisterh', 'father', 'niece'),
    ('kiran', 'father', 'son'),
    ('wife', 'mother', 'son'),
    ('kiran', 'father', 'daughter'),
    ('wife', 'mother', 'daughter'),
  ]) {
    f.relate(from, type, to);
  }
  f.missing.addAll(const {
    'gf': {MissingDetail.father, MissingDetail.mother},
    'gm': {
      MissingDetail.dateOfBirth,
      MissingDetail.mobile,
      MissingDetail.father,
      MissingDetail.mother,
    },
    'uncle': {MissingDetail.address},
    'daughter': {MissingDetail.dateOfBirth},
  });
  return f;
}
