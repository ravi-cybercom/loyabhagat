import 'user_profile.dart';

/// What the app knows about the current sign-in session.
class AuthSnapshot {
  const AuthSnapshot({required this.signedIn, this.accessToken, this.email});

  static const signedOut = AuthSnapshot(signedIn: false);

  final bool signedIn;

  /// Changes whenever the session changes (sign-in, refresh, second factor),
  /// so the profile is reloaded with the new assurance level.
  final String? accessToken;
  final String? email;
}

/// A new authenticator-app setup that the user still has to confirm.
class TotpEnrollment {
  const TotpEnrollment({
    required this.factorId,
    required this.secret,
    required this.uri,
  });

  final String factorId;

  /// The setup key the user types into their authenticator app.
  final String secret;

  /// `otpauth://` link that opens the authenticator app directly.
  final String uri;
}

/// Sign-in, session and second-factor operations.
///
/// The app never sees or stores a password: Google sign-in and emailed
/// one-time codes are handled by Supabase Auth.
abstract interface class AuthRepository {
  Stream<AuthSnapshot> authChanges();

  Future<void> signInWithGoogle();

  /// Emails a 6-digit sign-in code. Creates the account on first use; a new
  /// account has no roles until an admin gives it some.
  Future<void> sendEmailCode(String email);

  Future<void> verifyEmailCode({required String email, required String code});

  Future<void> signOut();

  Future<UserProfile?> fetchProfile();

  /// Id of the user's confirmed authenticator, or null if none is set up.
  Future<String?> verifiedTotpFactorId();

  /// Starts setting up an authenticator app (removes any unfinished setup).
  Future<TotpEnrollment> enrollTotp();

  /// Checks a code from the authenticator app. On success the session is
  /// upgraded to the second assurance level.
  Future<void> verifyTotp({required String factorId, required String code});
}
