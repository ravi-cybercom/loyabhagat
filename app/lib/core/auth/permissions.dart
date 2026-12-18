/// Permission codes, mirroring `core.permission` in the database
/// (supabase/migrations/20261217100300_roles_permissions_seed.sql).
///
/// The app uses permissions only to decide what to show. Every rule is
/// enforced again by the database, so hiding a button is never the security
/// boundary.
abstract final class Permission {
  static const devoteeRead = 'devotee.read';
  static const devoteeCreate = 'devotee.create';
  static const devoteeUpdate = 'devotee.update';
  static const devoteeArchive = 'devotee.archive';
  static const devoteeErase = 'devotee.erase';
  static const associationRead = 'devotee.association_status.read';
  static const familyRead = 'family.read';
  static const familyManage = 'family.manage';
  static const relationshipTypeManage = 'relationship_type.manage';
  static const mapView = 'map.view';
  static const locationViewCoordinates = 'location.view_coordinates';
  static const dashboardView = 'dashboard.view';
  static const userManage = 'user.manage';
  static const roleManage = 'role.manage';
  static const geographyManage = 'geography.manage';
  static const branchManage = 'branch.manage';
  static const categoryRead = 'category.read';
  static const categoryManage = 'category.manage';
  static const santManage = 'sant.manage';
  static const sevaManage = 'seva.manage';
  static const selfRead = 'self.read';
  static const selfRequestChange = 'self.request_change';
  static const registrationReview = 'registration.review';
  static const changeRequestReview = 'change_request.review';
  static const selfFamilyRead = 'self.family.read';
  static const importRun = 'import.run';
  static const devoteeHistoryRead = 'devotee.history.read';
  static const auditRead = 'audit.read';
  static const settingsManage = 'settings.manage';
}

/// The set of permission codes the signed-in user holds.
class PermissionSet {
  const PermissionSet(this._codes);

  factory PermissionSet.fromJson(Object? json) => PermissionSet({
    for (final code in (json as List<dynamic>? ?? const [])) code as String,
  });

  static const empty = PermissionSet({});

  final Set<String> _codes;

  bool has(String code) => _codes.contains(code);

  bool hasAny(Iterable<String> codes) => codes.any(_codes.contains);

  bool get isEmpty => _codes.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is PermissionSet &&
      other._codes.length == _codes.length &&
      other._codes.containsAll(_codes);

  @override
  int get hashCode => Object.hashAllUnordered(_codes);
}
