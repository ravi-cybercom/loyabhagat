import 'dart:async';

import 'package:loya_bhagat/core/admin/admin_models.dart';
import 'package:loya_bhagat/core/admin/admin_repository.dart';
import 'package:loya_bhagat/core/auth/auth_repository.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/auth/user_profile.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';

UserProfile profileWith({
  Set<String> permissions = const {},
  List<String> roles = const [],
  bool isActive = true,
  bool mfaRequired = false,
  String aal = 'aal1',
  String? name = 'Asha Patel',
  bool globalScope = false,
  List<String> scopes = const [],
  String? devoteeId,
}) => UserProfile(
  userId: 'u1',
  displayName: name,
  isActive: isActive,
  roles: roles,
  permissions: PermissionSet(permissions),
  mfaRequired: mfaRequired,
  aal: aal,
  globalScope: globalScope,
  scopes: scopes,
  devoteeId: devoteeId,
);

/// In-memory AuthRepository. Tests drive sign-in state through [emit].
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.profile, bool signedIn = false})
    : _current = signedIn
          ? const AuthSnapshot(signedIn: true, accessToken: 't1')
          : AuthSnapshot.signedOut;

  UserProfile? profile;
  AuthSnapshot _current;
  final _controller = StreamController<AuthSnapshot>.broadcast();

  final calls = <String>[];
  String? verifiedFactor;
  Object? verifyError;

  void emit(AuthSnapshot snapshot) {
    _current = snapshot;
    _controller.add(snapshot);
  }

  @override
  Stream<AuthSnapshot> authChanges() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  Future<UserProfile?> fetchProfile() async => profile;

  /// Whether a new account is signed in at once (email check turned off).
  bool confirmsEmail = false;

  @override
  Future<void> logIn({required String email, required String password}) async {
    calls.add('login:$email:$password');
    if (verifyError != null) throw verifyError!;
    emit(AuthSnapshot(signedIn: true, accessToken: 'login', email: email));
  }

  @override
  Future<bool> createAccount({
    required String email,
    required String password,
  }) async {
    calls.add('create:$email:$password');
    if (verifyError != null) throw verifyError!;
    if (confirmsEmail) return false;
    emit(AuthSnapshot(signedIn: true, accessToken: 'new', email: email));
    return true;
  }

  @override
  Future<void> sendPasswordLink(String email) async {
    calls.add('link:$email');
    if (verifyError != null) throw verifyError!;
  }

  @override
  Future<void> setPassword(String password) async {
    calls.add('password:$password');
    if (verifyError != null) throw verifyError!;
    emit(
      AuthSnapshot(
        signedIn: true,
        accessToken: _current.accessToken,
        email: _current.email,
      ),
    );
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    emit(AuthSnapshot.signedOut);
  }

  @override
  Future<String?> verifiedTotpFactorId() async => verifiedFactor;

  @override
  Future<TotpEnrollment> enrollTotp() async {
    calls.add('enroll');
    return const TotpEnrollment(
      factorId: 'f-new',
      secret: 'JBSWY3DPEHPK3PXP',
      uri: 'otpauth://totp/Loya%20Bhagat?secret=JBSWY3DPEHPK3PXP',
    );
  }

  @override
  Future<void> verifyTotp({
    required String factorId,
    required String code,
  }) async {
    calls.add('totp:$factorId:$code');
    if (verifyError != null) throw verifyError!;
  }
}

class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository({
    List<AdminUser>? users,
    List<RoleInfo>? roles,
    List<PermissionInfo>? permissions,
  }) : users = users ?? [],
       roles = roles ?? [],
       permissions = permissions ?? [];

  List<AdminUser> users;
  List<RoleInfo> roles;
  List<PermissionInfo> permissions;
  final calls = <String>[];
  AppException? failWith;

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  @override
  Future<List<AdminUser>> listUsers() async => users;

  @override
  Future<List<RoleInfo>> listRoles() async => roles;

  @override
  Future<List<PermissionInfo>> listPermissions() async => permissions;

  @override
  Future<String> inviteUser({
    required String email,
    String? displayName,
    required List<String> roles,
  }) async {
    await _record('invite:$email:${roles.join(',')}');
    return 'new-id';
  }

  @override
  Future<void> setUserRoles(String userId, List<String> roles) =>
      _record('roles:$userId:${roles.join(',')}');

  @override
  Future<void> setUserPermissions(String userId, List<String> permissions) =>
      _record('perms:$userId:${permissions.join(',')}');

  @override
  Future<void> setUserActive(
    String userId, {
    required bool active,
    String? reason,
  }) => _record('active:$userId:$active:${reason ?? ''}');

  @override
  Future<void> resetSecondFactor(String userId) => _record('mfa:$userId');

  @override
  Future<void> createRole({
    required String code,
    required String name,
    String? description,
    required bool requiresMfa,
  }) => _record('createRole:$code:$name:$requiresMfa');

  @override
  Future<void> updateRole({
    required String code,
    required String name,
    String? description,
    required bool requiresMfa,
  }) => _record('updateRole:$code:$name:$requiresMfa');

  @override
  Future<void> setRolePermissions(String code, Set<String> permissions) =>
      _record('rolePerms:$code:${(permissions.toList()..sort()).join(',')}');
}

AdminUser adminUser({
  String id = '00000000-0000-0000-0000-0000000000b4',
  String? name = 'Ravi Shah',
  String? email = 'ravi@example.org',
  bool active = true,
  List<String> roles = const ['editor'],
}) => AdminUser(
  userId: id,
  displayName: name,
  email: email,
  phone: null,
  isActive: active,
  roles: roles,
  extraPermissions: const [],
  lastLoginAt: null,
  createdAt: null,
);

const editorRole = RoleInfo(
  code: 'editor',
  name: 'Editor',
  description: null,
  isSystem: true,
  requiresMfa: false,
  permissions: {'devotee.read'},
  userCount: 1,
);

const adminRole = RoleInfo(
  code: 'admin',
  name: 'Admin',
  description: null,
  isSystem: true,
  requiresMfa: true,
  permissions: {'devotee.read', 'user.manage', 'role.manage'},
  userCount: 1,
);

const permissionCatalog = [
  PermissionInfo(code: 'devotee.read', module: 'devotee', description: null),
  PermissionInfo(
    code: 'dashboard.view',
    module: 'dashboard',
    description: null,
  ),
  PermissionInfo(code: 'user.manage', module: 'admin', description: null),
  PermissionInfo(code: 'role.manage', module: 'admin', description: null),
];

/// A signed-in snapshot with a new token (forces the profile to reload).
class AuthSnapshotForTest extends AuthSnapshot {
  const AuthSnapshotForTest(String token)
    : super(signedIn: true, accessToken: token);
}
