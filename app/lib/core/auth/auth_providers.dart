import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'permissions.dart';

/// Permissions of the signed-in user.
///
/// M0 has no sign-in yet, so this is empty and the shell shows only Home and
/// Menu. M2 replaces it with a provider that loads `get_my_profile` after
/// sign-in.
final permissionsProvider = Provider<PermissionSet>(
  (ref) => PermissionSet.empty,
);
