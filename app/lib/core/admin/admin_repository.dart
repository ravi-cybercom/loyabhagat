import 'admin_models.dart';

/// User and role management. Each call is checked by the database
/// (user.manage or role.manage, plus the second factor for admins).
abstract interface class AdminRepository {
  Future<List<AdminUser>> listUsers();

  /// Creates a sign-in account for [email] with [roles]. The person then
  /// signs in with Google or an emailed code using that address.
  Future<String> inviteUser({
    required String email,
    String? displayName,
    required List<String> roles,
  });

  Future<void> setUserRoles(String userId, List<String> roles);

  Future<void> setUserPermissions(String userId, List<String> permissions);

  /// Turns an account off (signs them out and blocks sign-in) or back on.
  Future<void> setUserActive(
    String userId, {
    required bool active,
    String? reason,
  });

  /// Removes the user's authenticator so they can set it up again.
  Future<void> resetSecondFactor(String userId);

  Future<List<RoleInfo>> listRoles();

  Future<List<PermissionInfo>> listPermissions();

  Future<void> createRole({
    required String code,
    required String name,
    String? description,
    required bool requiresMfa,
  });

  Future<void> updateRole({
    required String code,
    required String name,
    String? description,
    required bool requiresMfa,
  });

  Future<void> setRolePermissions(String code, Set<String> permissions);
}
