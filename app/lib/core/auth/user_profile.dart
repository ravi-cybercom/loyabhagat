import 'permissions.dart';

/// The signed-in user's profile as returned by the `get_my_profile` RPC.
class UserProfile {
  const UserProfile({
    required this.userId,
    required this.displayName,
    required this.isActive,
    required this.roles,
    required this.permissions,
    this.devoteeId,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    userId: json['user_id'] as String,
    displayName: json['display_name'] as String?,
    isActive: json['is_active'] as bool? ?? false,
    devoteeId: json['devotee_id'] as String?,
    roles: [
      for (final r in json['roles'] as List<dynamic>? ?? const []) r as String,
    ],
    permissions: PermissionSet.fromJson(json['permissions']),
  );

  final String userId;
  final String? displayName;
  final bool isActive;
  final String? devoteeId;
  final List<String> roles;
  final PermissionSet permissions;
}
