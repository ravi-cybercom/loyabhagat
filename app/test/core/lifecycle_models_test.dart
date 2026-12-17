import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/lifecycle/lifecycle_models.dart';

void main() {
  test('life status reads death details and history', () {
    final info = LifeStatusInfo.fromJson({
      'life_status': 'deceased',
      'death': {
        'date_of_death': '2026-11-01',
        'is_approximate': true,
        'location': 'Ahmedabad',
        'recorded_at': '2026-12-17T06:00:00Z',
        'recorded_by': 'Asha',
      },
      'history': [
        {
          'id': 'h1',
          'status': 'deceased',
          'date_of_death': '2026-11-01',
          'is_approximate': true,
          'changed_at': '2026-12-17T06:00:00Z',
          'changed_by': 'Asha',
        },
      ],
      'can_mark_deceased': false,
      'can_restore': true,
    });
    expect(info.isDeceased, isTrue);
    expect(info.death!.dateOfDeath, DateTime(2026, 11, 1));
    expect(info.death!.isApproximate, isTrue);
    expect(info.history.single.isDeceased, isTrue);
    expect(info.canRestore, isTrue);
  });

  test('admin section parts the user may not see are null', () {
    final s = AdminSection.fromJson({
      'association': null,
      'can_set_association': false,
      'notes': null,
      'can_write_note': false,
      'can_write_admin_only': false,
    });
    expect(s.isEmpty, isTrue);
  });

  test('association status and notes are read', () {
    final s = AdminSection.fromJson({
      'association': {
        'status': 'temporarily_away',
        'since': '2026-12-01T00:00:00Z',
        'history': [
          {
            'id': 'a1',
            'previous_status': 'active',
            'new_status': 'temporarily_away',
            'reason': 'Working abroad',
            'changed_at': '2026-12-01T00:00:00Z',
            'changed_by': 'Asha',
          },
        ],
      },
      'can_set_association': true,
      'notes': [
        {
          'id': 'n1',
          'note_type': 'family',
          'note': 'Lives with his son',
          'visibility': 'admin_and_editor',
          'created_at': '2026-12-02T00:00:00Z',
          'created_by': 'Asha',
          'can_remove': true,
        },
      ],
      'can_write_note': true,
      'can_write_admin_only': false,
    });
    expect(s.association!.status, AssociationStatus.temporarilyAway);
    expect(
      s.association!.history.single.previousStatus,
      AssociationStatus.active,
    );
    expect(s.notes!.single.type, NoteType.family);
    expect(s.notes!.single.visibility, NoteVisibility.adminAndEditor);
    expect(
      AssociationStatus.fromCode('under_review'),
      AssociationStatus.underReview,
    );
  });
}
