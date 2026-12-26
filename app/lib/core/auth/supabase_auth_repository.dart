import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'auth_repository.dart';
import 'user_profile.dart';

/// Deep link that the emailed links (new password, confirm email) return to.
/// Registered in android/app/src/main/AndroidManifest.xml and in Supabase
/// Auth's redirect URLs.
const appRedirectUrl = 'org.loyabhagat.app://login-callback';

/// Where sign-in returns to. The website returns to its own address, which
/// must also be in Supabase Auth's redirect URLs (docs/09-website.md).
String get authRedirectUrl => kIsWeb ? siteAddress(Uri.base) : appRedirectUrl;

/// The website's address without the page being shown.
String siteAddress(Uri current) =>
    '${current.origin}${current.path.replaceFirst(RegExp(r'[^/]*$'), '')}';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  /// Set by a "Forgot password?" link and kept through the authenticator step,
  /// which replaces the session, until the new password is saved.
  bool _choosingPassword = false;

  AuthSnapshot _snapshot(Session? session) => session == null
      ? AuthSnapshot.signedOut
      : AuthSnapshot(
          signedIn: true,
          accessToken: session.accessToken,
          email: session.user.email,
          choosingPassword: _choosingPassword,
        );

  @override
  Stream<AuthSnapshot> authChanges() async* {
    yield _snapshot(_auth.currentSession);
    yield* _auth.onAuthStateChange.map((state) {
      switch (state.event) {
        case AuthChangeEvent.passwordRecovery:
          _choosingPassword = true;
        // Changing the password is the only user update the app makes.
        case AuthChangeEvent.userUpdated || AuthChangeEvent.signedOut:
          _choosingPassword = false;
        default:
      }
      if (state.event == AuthChangeEvent.signedIn) {
        // Last sign-in time and the audit log. Failure must not block the app.
        unawaited(
          _client.rpc<void>('record_login').then((_) {}, onError: (_) {}),
        );
      }
      return _snapshot(state.session);
    });
  }

  @override
  Future<void> logIn({required String email, required String password}) =>
      _guard(() => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<bool> createAccount({
    required String email,
    required String password,
  }) => _guard(() async {
    final res = await _auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: authRedirectUrl,
    );
    return res.session != null;
  });

  @override
  Future<void> sendPasswordLink(String email) => _guard(
    () => _auth.resetPasswordForEmail(email, redirectTo: authRedirectUrl),
  );

  @override
  Future<void> setPassword(String password) =>
      _guard(() => _auth.updateUser(UserAttributes(password: password)));

  @override
  Future<void> signOut() async {
    try {
      await _client.rpc<void>('record_logout');
    } catch (_) {
      // Signing out must always work, even offline.
    }
    await _auth.signOut();
  }

  @override
  Future<UserProfile?> fetchProfile() => _guard(() async {
    final data = await _client.rpc<dynamic>('get_my_profile');
    if (data == null) return null;
    return UserProfile.fromJson(Map<String, dynamic>.from(data as Map));
  });

  @override
  Future<String?> verifiedTotpFactorId() => _guard(() async {
    final factors = await _auth.mfa.listFactors();
    return factors.totp.isEmpty ? null : factors.totp.first.id;
  });

  @override
  Future<TotpEnrollment> enrollTotp() => _guard(() async {
    final factors = await _auth.mfa.listFactors();
    for (final f in factors.all) {
      if (f.factorType == FactorType.totp &&
          f.status == FactorStatus.unverified) {
        await _auth.mfa.unenroll(f.id);
      }
    }
    final res = await _auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: 'Loya Bhagat',
    );
    final totp = res.totp;
    if (totp == null) {
      throw const AppException('Authenticator setup is not available.');
    }
    return TotpEnrollment(factorId: res.id, secret: totp.secret, uri: totp.uri);
  });

  @override
  Future<void> verifyTotp({required String factorId, required String code}) =>
      _guard(
        () => _auth.mfa.challengeAndVerify(factorId: factorId, code: code),
      );

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthRetryableFetchException catch (e) {
      throw AppException(e.message, code: AppException.offline);
    } on AuthException catch (e) {
      throw AppException(e.message, code: e.code ?? e.statusCode);
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
