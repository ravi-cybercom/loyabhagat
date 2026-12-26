import 'permissions.dart';
import 'user_profile.dart';

/// Where the signed-in state lets the user go.
enum Gate {
  /// Session or profile still loading.
  loading,
  signedOut,

  /// Role needs an authenticator code that this session has not given.
  needsSecondFactor,

  /// Came in through a "Forgot password?" link: choose the new password.
  needsPassword,

  /// An admin turned the account off.
  inactive,

  /// The profile could not be loaded.
  error,
  ready,
}

Gate computeGate({
  required bool authLoading,
  required bool signedIn,
  required bool profileLoading,
  required bool profileFailed,
  required UserProfile? profile,
  bool choosingPassword = false,
}) {
  if (authLoading) return Gate.loading;
  if (!signedIn) return Gate.signedOut;
  if (profile == null) {
    if (profileFailed) return Gate.error;
    return profileLoading ? Gate.loading : Gate.error;
  }
  if (!profile.isActive) return Gate.inactive;
  if (profile.needsSecondFactor) return Gate.needsSecondFactor;
  // After the second factor: Supabase wants it before a password change.
  if (choosingPassword) return Gate.needsPassword;
  return Gate.ready;
}

const _gateRoutes = {
  Gate.loading: '/splash',
  Gate.signedOut: '/sign-in',
  Gate.needsSecondFactor: '/mfa',
  Gate.needsPassword: '/set-password',
  Gate.inactive: '/account-disabled',
  Gate.error: '/session-error',
};

/// Whether [location] is one of the screens shown while not signed in and ready.
bool isGateLocation(String location) => _gateRoutes.values.contains(location);

/// Screens that need one of these permissions, apart from the bottom tabs.
const _protectedScreens = {
  '/menu/users': [Permission.userManage],
  '/menu/roles': [Permission.roleManage],
  '/menu/geography': [Permission.geographyManage],
  '/menu/branches': [Permission.branchManage],
  '/menu/categories': [Permission.categoryRead, Permission.categoryManage],
  '/menu/sants': [Permission.santManage],
  '/menu/seva': [Permission.sevaManage],
  '/menu/relationships': [Permission.relationshipTypeManage],
  '/menu/registrations': [Permission.registrationReview],
  '/menu/change-requests': [Permission.changeRequestReview],
  '/menu/import': [Permission.importRun],
  '/menu/activity': [Permission.auditRead],
  '/menu/settings': [Permission.settingsManage],
  '/menu/deletion-requests': [Permission.devoteeErase],
  '/home/request-change': [Permission.selfRequestChange],
  '/home/report': [Permission.dashboardView],
  '/home/devotees': [Permission.devoteeRead],
};

/// Devotee screens that need more than the tab's devotee.read.
final _devoteeScreens = [
  (RegExp(r'^/devotees/new$'), Permission.devoteeCreate),
  (RegExp(r'^/devotees/[^/]+/edit$'), Permission.devoteeUpdate),
  (RegExp(r'^/devotees/[^/]+/addresses/'), Permission.devoteeUpdate),
  (RegExp(r'^/devotees/[^/]+/marriage$'), Permission.familyManage),
  (RegExp(r'^/devotees/[^/]+/history$'), Permission.devoteeHistoryRead),
];

/// The redirect for [location], or null to stay. [tabAllowed] says whether a
/// bottom-tab path is visible for the user (null for paths that are not tabs).
String? redirectFor({
  required Gate gate,
  required String location,
  required PermissionSet permissions,
  required bool? Function(String location) tabAllowed,
}) {
  final target = _gateRoutes[gate];
  if (target != null) {
    return location == target ? null : target;
  }
  // The Families tab is gone; an old bookmark on the website still opens.
  if (location.startsWith('/families')) return '/home';
  // Ready: leave the sign-in screens.
  if (isGateLocation(location)) return '/home';

  for (final entry in _protectedScreens.entries) {
    if (location.startsWith(entry.key) && !permissions.hasAny(entry.value)) {
      return entry.key.startsWith('/home') ? '/home' : '/menu';
    }
  }
  // Only someone with no access yet registers.
  if (location.startsWith('/home/register') && !permissions.isEmpty) {
    return '/home';
  }
  if (tabAllowed(location) == false) return '/home';
  for (final (pattern, permission) in _devoteeScreens) {
    if (pattern.hasMatch(location) && !permissions.has(permission)) {
      return '/devotees';
    }
  }
  return null;
}
