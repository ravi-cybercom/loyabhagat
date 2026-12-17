import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/lookups/lookups_models.dart';

void main() {
  test('reads a category with and without a count', () {
    final c = Category.fromJson({
      'id': 'c1',
      'name': 'Good',
      'name_gu': 'સારા',
      'sort_order': 1,
      'is_active': true,
      'devotee_count': 4,
    });
    expect(c.nameGu, 'સારા');
    expect(c.devoteeCount, 4);
    final hidden = Category.fromJson({
      'id': 'c2',
      'name': 'Best',
      'sort_order': 3,
      'is_active': false,
      'devotee_count': null,
    });
    expect(hidden.devoteeCount, isNull);
    expect(hidden.isActive, isFalse);
  });

  test('reads a category with its history', () {
    final info = CategoryInfo.fromJson({
      'current': {
        'assignment_id': 'a2',
        'category_id': 'c3',
        'name': 'Best',
        'is_active': true,
        'valid_from': '2026-12-17',
      },
      'history': [
        {
          'assignment_id': 'a1',
          'category_id': 'c1',
          'name': 'Good',
          'valid_from': '2025-01-01',
          'valid_to': '2026-12-17',
          'reason': 'Joined',
          'end_reason': 'Leads seva',
        },
      ],
      'can_change': true,
    });
    expect(info.current!.name, 'Best');
    expect(info.current!.isOpen, isTrue);
    expect(info.history.single.isOpen, isFalse);
    expect(info.history.single.endReason, 'Leads seva');
    expect(info.canChange, isTrue);
  });

  test('reads a Sant with a photo and branches', () {
    final s = Sant.fromJson({
      'id': 's1',
      'title': 'Swami',
      'name': 'Gyan',
      'is_active': true,
      'photo': {'path': 's1/p.jpg', 'thumb_path': 's1/p_thumb.jpg'},
      'branches': [
        {
          'sant_branch_id': 'sb1',
          'branch_id': 'b1',
          'name': 'Ahmedabad',
          'valid_from': '2026-01-01',
        },
      ],
    });
    expect(
      santDisplayName(title: s.title, name: s.name, lang: 'en'),
      'Swami Gyan',
    );
    expect(s.photo!.thumbPath, 's1/p_thumb.jpg');
    expect(s.branches.single.isOpen, isTrue);
    expect(
      Sant.fromJson({'id': 's2', 'name': 'Prem', 'is_active': false}).photo,
      isNull,
    );
  });

  test('reads a devotee\'s Sants and seva', () {
    final info = SantSevaInfo.fromJson({
      'sants': [
        {
          'link_id': 'l1',
          'sant_id': 's1',
          'name': 'Gyan',
          'is_active': true,
          'photo': null,
          'valid_from': '2026-01-01',
        },
      ],
      'sevas': [
        {
          'link_id': 'l2',
          'seva_type_id': 't1',
          'name': 'Food Seva',
          'level': 'experienced',
          'valid_from': '2026-01-01',
          'valid_to': '2026-12-01',
          'end_reason': 'Moved away',
        },
        {
          'link_id': 'l3',
          'seva_type_id': 't2',
          'name': 'Temple Seva',
          'level': null,
          'valid_from': '2026-01-01',
        },
      ],
      'can_edit': true,
    });
    expect(info.sants.single.name, 'Gyan');
    expect(info.sevas.first.level, SevaLevel.experienced);
    expect(info.sevas.first.isOpen, isFalse);
    expect(info.sevas.last.level, isNull);
    expect(info.canEdit, isTrue);
    expect(SevaLevel.fromCode('can_help'), SevaLevel.canHelp);
  });
}
