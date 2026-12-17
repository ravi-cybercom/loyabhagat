import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'gate.dart';
import 'permissions.dart';
import 'supabase_auth_repository.dart';
import 'user_profile.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(Supabase.instance.client),
);

final authSnapshotProvider = StreamProvider<AuthSnapshot>(
  (ref) => ref.watch(authRepositoryProvider).authChanges(),
);

/// The signed-in user's profile, reloaded whenever the session changes.
final profileProvider = FutureProvider<UserProfile?>((ref) async {
  final token = ref.watch(
    authSnapshotProvider.select((s) => s.value?.accessToken),
  );
  if (token == null) return null;
  return ref.watch(authRepositoryProvider).fetchProfile();
});

/// Permissions of the signed-in user. Used only to decide what to show; the
/// database checks every request again.
final permissionsProvider = Provider<PermissionSet>(
  (ref) => ref.watch(profileProvider).value?.permissions ?? PermissionSet.empty,
);

final gateProvider = Provider<Gate>((ref) {
  final auth = ref.watch(authSnapshotProvider);
  final profile = ref.watch(profileProvider);
  return computeGate(
    authLoading: auth.isLoading && !auth.hasValue,
    signedIn: auth.value?.signedIn ?? false,
    profileLoading: profile.isLoading,
    profileFailed: profile.hasError,
    profile: profile.value,
  );
});
