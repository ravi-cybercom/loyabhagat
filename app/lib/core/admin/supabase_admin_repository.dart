import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  static const _function = 'admin-users';

  @override
  Future<List<AdminUser>> listUsers() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('admin_list_users');
    return [
      for (final r in rows)
        AdminUser.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  });

  @override
  Future<String> inviteUser({
    required String email,
    String? displayName,
    required List<String> roles,
  }) => _guard(() async {
    final res = await _client.functions.invoke(
      _function,
      body: {
        'action': 'invite',
        'email': email,
        'display_name': ?displayName,
        'roles': roles,
      },
    );
    return (res.data as Map)['user_id'] as String;
  });

  @override
  Future<void> setUserRoles(String userId, List<String> roles) => _guard(
    () => _client.rpc<void>(
      'admin_set_user_roles',
      params: {'p_user_id': userId, 'p_role_codes': roles},
    ),
  );

  @override
  Future<void> setUserPermissions(String userId, List<String> permissions) =>
      _guard(
        () => _client.rpc<void>(
          'admin_set_user_permissions',
          params: {'p_user_id': userId, 'p_permission_codes': permissions},
        ),
      );

  @override
  Future<void> setUserActive(
    String userId, {
    required bool active,
    String? reason,
  }) => _guard(
    () => _client.functions.invoke(
      _function,
      body: {
        'action': 'set_active',
        'user_id': userId,
        'active': active,
        'reason': ?reason,
      },
    ),
  );

  @override
  Future<void> resetSecondFactor(String userId) => _guard(
    () => _client.functions.invoke(
      _function,
      body: {'action': 'reset_mfa', 'user_id': userId},
    ),
  );

  @override
  Future<List<RoleInfo>> listRoles() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('admin_list_roles');
    return [
      for (final r in rows)
        RoleInfo.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  });

  @override
  Future<List<PermissionInfo>> listPermissions() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('admin_list_permissions');
    return [
      for (final r in rows)
        PermissionInfo.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  });

  @override
  Future<void> createRole({
    required String code,
    required String name,
    String? description,
    required bool requiresMfa,
  }) => _guard(
    () => _client.rpc<void>(
      'admin_create_role',
      params: {
        'p_code': code,
        'p_name': name,
        'p_description': description,
        'p_requires_mfa': requiresMfa,
      },
    ),
  );

  @override
  Future<void> updateRole({
    required String code,
    required String name,
    String? description,
    required bool requiresMfa,
  }) => _guard(
    () => _client.rpc<void>(
      'admin_update_role',
      params: {
        'p_code': code,
        'p_name': name,
        'p_description': description,
        'p_requires_mfa': requiresMfa,
      },
    ),
  );

  @override
  Future<void> setRolePermissions(String code, Set<String> permissions) =>
      _guard(
        () => _client.rpc<void>(
          'admin_set_role_permissions',
          params: {
            'p_role_code': code,
            'p_permission_codes': permissions.toList()..sort(),
          },
        ),
      );

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map && details['error'] is String
          ? details['error'] as String
          : (e.reasonPhrase ?? 'Request failed');
      throw AppException(message, code: '${e.status}');
    }
  }
}
