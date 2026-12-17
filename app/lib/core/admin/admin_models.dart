/// A sign-in account as listed for admins (`admin_list_users`).
class AdminUser {
  const AdminUser({
    required this.userId,
    required this.displayName,
    required this.email,
    required this.phone,
    required this.isActive,
    required this.roles,
    required this.extraPermissions,
    required this.lastLoginAt,
    required this.createdAt,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    userId: json['user_id'] as String,
    displayName: json['display_name'] as String?,
    email: json['email'] as String?,
    phone: json['phone'] as String?,
    isActive: json['is_active'] as bool? ?? false,
    roles: _strings(json['roles']),
    extraPermissions: _strings(json['extra_permissions']),
    lastLoginAt: _date(json['last_login_at']),
    createdAt: _date(json['created_at']),
  );

  final String userId;
  final String? displayName;
  final String? email;
  final String? phone;
  final bool isActive;
  final List<String> roles;
  final List<String> extraPermissions;
  final DateTime? lastLoginAt;
  final DateTime? createdAt;

  /// Name to show: display name, else email, else phone.
  String get label => displayName ?? email ?? phone ?? userId;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      displayName,
      email,
      phone,
    ].any((v) => v != null && v.toLowerCase().contains(q));
  }
}

class RoleInfo {
  const RoleInfo({
    required this.code,
    required this.name,
    required this.description,
    required this.isSystem,
    required this.requiresMfa,
    required this.permissions,
    required this.userCount,
  });

  factory RoleInfo.fromJson(Map<String, dynamic> json) => RoleInfo(
    code: json['code'] as String,
    name: json['name'] as String,
    description: json['description'] as String?,
    isSystem: json['is_system'] as bool? ?? false,
    requiresMfa: json['requires_mfa'] as bool? ?? false,
    permissions: _strings(json['permissions']).toSet(),
    userCount: (json['user_count'] as num?)?.toInt() ?? 0,
  );

  final String code;
  final String name;
  final String? description;
  final bool isSystem;
  final bool requiresMfa;
  final Set<String> permissions;
  final int userCount;

  /// The Admin role always holds every permission.
  bool get isLocked => code == 'admin';
}

class PermissionInfo {
  const PermissionInfo({
    required this.code,
    required this.module,
    required this.description,
  });

  factory PermissionInfo.fromJson(Map<String, dynamic> json) => PermissionInfo(
    code: json['code'] as String,
    module: json['module'] as String,
    description: json['description'] as String?,
  );

  final String code;
  final String module;
  final String? description;
}

/// Groups permissions by module, keeping the catalogue order.
Map<String, List<PermissionInfo>> groupByModule(
  Iterable<PermissionInfo> permissions,
) {
  final groups = <String, List<PermissionInfo>>{};
  for (final p in permissions) {
    groups.putIfAbsent(p.module, () => []).add(p);
  }
  return groups;
}

List<String> _strings(Object? value) => [
  for (final v in value as List<dynamic>? ?? const []) v as String,
];

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;
