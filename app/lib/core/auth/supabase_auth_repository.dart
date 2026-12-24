import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'auth_repository.dart';
import 'user_profile.dart';

/// Deep link that Google sign-in and the email sign-in link return to.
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

  AuthSnapshot _snapshot(Session? session) => session == null
      ? AuthSnapshot.signedOut
      : AuthSnapshot(
          signedIn: true,
          accessToken: session.accessToken,
          email: session.user.email,
        );

  @override
  Stream<AuthSnapshot> authChanges() async* {
    yield _snapshot(_auth.currentSession);
    yield* _auth.onAuthStateChange.map((state) {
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
  Future<void> signInWithGoogle() => _guard(
    () => _auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: authRedirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    ),
  );

  @override
  Future<void> sendEmailCode(String email) => _guard(
    // Supabase's default email holds a link; tapping it on this phone opens
    // the app through the deep link and signs in. A custom template can
    // send {{ .Token }} instead, which verifyEmailCode accepts.
    () => _auth.signInWithOtp(
      email: email,
      shouldCreateUser: true,
      emailRedirectTo: authRedirectUrl,
    ),
  );

  @override
  Future<void> verifyEmailCode({required String email, required String code}) =>
      _guard(
        () => _auth.verifyOTP(email: email, token: code, type: OtpType.email),
      );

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
    } on AuthException catch (e) {
      throw AppException(e.message, code: e.code ?? e.statusCode);
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
