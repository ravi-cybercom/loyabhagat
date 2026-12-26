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

/// The address the website was opened at, before sign-in tidies it up. Null in
/// the phone app, where links do not start it this way.
final openedAtProvider = Provider<Uri?>((ref) => null);

/// True when the website was opened from an emailed link that did not work: it
/// was used or expired, or it was asked for in another browser.
final signInLinkFailedProvider = Provider<bool>((ref) {
  final opened = ref.watch(openedAtProvider)?.queryParameters ?? const {};
  return opened.containsKey('error') ||
      (opened.containsKey('code') && ref.watch(authSnapshotProvider).hasError);
});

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
    choosingPassword: auth.value?.choosingPassword ?? false,
  );
});
