import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/user_profile.dart';

void main() {
  test('profile parses the get_my_profile RPC response', () {
    final profile = UserProfile.fromJson({
      'user_id': '00000000-0000-0000-0000-0000000000a3',
      'display_name': 'Test Editor',
      'is_active': true,
      'devotee_id': null,
      'roles': ['editor'],
      'permissions': ['devotee.create', 'devotee.read'],
    });
    expect(profile.roles, ['editor']);
    expect(profile.permissions.has('devotee.create'), isTrue);
    expect(profile.permissions.has('user.manage'), isFalse);
  });
}
