import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/admin/admin_models.dart';
import 'package:loya_bhagat/core/auth/user_profile.dart';

void main() {
  test('AdminUser.fromJson and search', () {
    final u = AdminUser.fromJson({
      'user_id': 'u1',
      'display_name': null,
      'email': 'asha@example.org',
      'phone': null,
      'is_active': true,
      'roles': ['editor'],
      'extra_permissions': <String>[],
      'last_login_at': '2026-12-17T07:00:00Z',
      'created_at': '2026-12-01T00:00:00Z',
    });
    expect(u.label, 'asha@example.org');
    expect(u.roles, ['editor']);
    expect(u.lastLoginAt, isNotNull);
    expect(u.matches('ASHA'), isTrue);
    expect(u.matches('ravi'), isFalse);
    expect(u.matches(''), isTrue);
  });

  test('RoleInfo.fromJson and admin lock', () {
    final r = RoleInfo.fromJson({
      'code': 'admin',
      'name': 'Admin',
      'description': null,
      'is_system': true,
      'requires_mfa': true,
      'permissions': ['a.b', 'c.d'],
      'user_count': 2,
    });
    expect(r.isLocked, isTrue);
    expect(r.requiresMfa, isTrue);
    expect(r.permissions, {'a.b', 'c.d'});
    expect(r.userCount, 2);
  });

  test('groupByModule keeps order', () {
    final groups = groupByModule(const [
      PermissionInfo(
        code: 'devotee.read',
        module: 'devotee',
        description: null,
      ),
      PermissionInfo(code: 'user.manage', module: 'admin', description: null),
      PermissionInfo(
        code: 'devotee.create',
        module: 'devotee',
        description: null,
      ),
    ]);
    expect(groups.keys, ['devotee', 'admin']);
    expect(groups['devotee']!.map((p) => p.code), [
      'devotee.read',
      'devotee.create',
    ]);
  });

  test('UserProfile reads the second-factor fields', () {
    final p = UserProfile.fromJson({
      'user_id': 'u1',
      'display_name': 'A',
      'is_active': true,
      'roles': ['admin'],
      'permissions': <String>[],
      'mfa_required': true,
      'aal': 'aal1',
    });
    expect(p.needsSecondFactor, isTrue);
  });
}
