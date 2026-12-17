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
    this.mfaRequired = false,
    this.aal = 'aal1',
    this.globalScope = false,
    this.scopes = const [],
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
    mfaRequired: json['mfa_required'] as bool? ?? false,
    aal: json['aal'] as String? ?? 'aal1',
    globalScope: json['global_scope'] as bool? ?? false,
    scopes: [
      for (final s in json['scopes'] as List<dynamic>? ?? const []) s as String,
    ],
  );

  final String userId;
  final String? displayName;
  final bool isActive;
  final String? devoteeId;
  final List<String> roles;
  final PermissionSet permissions;

  /// The user holds a role that needs a second factor (authenticator app).
  final bool mfaRequired;

  /// Assurance level of this session: `aal1` (one factor) or `aal2`.
  final String aal;

  /// The user sees every area (Admin, Restricted Admin).
  final bool globalScope;

  /// Names of the places and branches the user is limited to.
  final List<String> scopes;

  /// True when the second factor is needed but this session has not given it.
  bool get needsSecondFactor => mfaRequired && aal != 'aal2';
}
