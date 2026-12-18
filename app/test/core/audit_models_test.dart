import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/audit/audit_models.dart';
import 'package:loya_bhagat/core/settings/settings_models.dart';

void main() {
  AuditEntry parse(String action, Map<String, dynamic>? diff) =>
      AuditEntry.fromJson({
        'id': 7,
        'at': '2026-12-18T10:00:00Z',
        'action': action,
        'table_name': 'core.devotee_address',
        'diff': diff,
      });

  test('a change lists each field with old and new values', () {
    final e = parse('update', {
      'occupation': {'old': 'Farmer', 'new': 'Teacher'},
      'blood_group': {'old': null, 'new': 'B+'},
    });
    expect(e.table, 'devotee_address');
    expect(e.changes.map((c) => (c.field, c.before, c.after)), [
      ('occupation', 'Farmer', 'Teacher'),
      ('blood_group', null, 'B+'),
    ]);
  });

  test('an addition lists filled fields without ids', () {
    final e = parse('insert', {
      'new': {
        'id': 'a1',
        'devotee_id': 'd1',
        'full_address': '12 Shanti Nagar',
        'landmark': null,
        'postal_code': '',
        'created_at': '2026-12-18',
      },
    });
    expect(e.changes.map((c) => (c.field, c.before, c.after)), [
      ('full_address', null, '12 Shanti Nagar'),
    ]);
  });

  test('a removal keeps the old values', () {
    final e = parse('delete', {
      'old': {'id': 'a1', 'value': '9876543210'},
    });
    expect(e.changes.single.before, '9876543210');
    expect(e.changes.single.after, isNull);
  });

  test('entries without a diff have no changes', () {
    expect(parse('login', null).changes, isEmpty);
  });

  test('a page knows where the next one starts', () {
    final page = AuditPage.fromJson({
      'entries': [
        {'id': 9, 'at': '2026-12-18T10:00:00Z', 'action': 'login'},
      ],
      'next_before': 9,
    });
    expect(page.entries.single.id, 9);
    expect(page.nextBefore, 9);
    expect(
      AuditPage.fromJson({'entries': [], 'next_before': null}).nextBefore,
      isNull,
    );
  });

  test('filters send only what is set, with whole days', () {
    expect(const AuditFilters().toJson(), isEmpty);
    final f = AuditFilters(
      actorId: 'u1',
      actorName: 'Asha',
      action: 'delete',
      recordId: '  r1 ',
      from: DateTime(2026, 1, 5),
      to: DateTime(2026, 2, 1),
    );
    expect(f.toJson(), {
      'actor_id': 'u1',
      'action': 'delete',
      'record_id': 'r1',
      'from': '2026-01-05',
      'to': '2026-02-01',
    });
    expect(f.count, 4);
  });

  test('settings fall back to Gujarat when no map start is saved', () {
    final s = AppSettings.fromJson({
      'registration_open': false,
      'map_start': null,
      'consent': {
        'version': '2027-01-v2',
        'body_en': 'English text',
        'body_gu': 'ગુજરાતી લખાણ',
        'published_at': '2027-01-01T00:00:00Z',
      },
    });
    expect(s.registrationOpen, isFalse);
    expect(s.mapStart, same(defaultMapStart));
    expect(s.consent!.version, '2027-01-v2');
    expect(s.consent!.body('gu'), 'ગુજરાતી લખાણ');
    expect(s.consent!.body('en'), 'English text');

    final m = AppSettings.fromJson({
      'registration_open': true,
      'map_start': {'lat': 23.02, 'lng': 72.57, 'zoom': 9},
    });
    expect(m.mapStart.centre.latitude, 23.02);
    expect(m.mapStart.zoom, 9.0);
    expect(m.consent, isNull);
  });
}
