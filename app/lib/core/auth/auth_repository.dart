import 'user_profile.dart';

/// What the app knows about the current sign-in session.
class AuthSnapshot {
  const AuthSnapshot({
    required this.signedIn,
    this.accessToken,
    this.email,
    this.choosingPassword = false,
  });

  static const signedOut = AuthSnapshot(signedIn: false);

  final bool signedIn;

  /// Changes whenever the session changes (sign-in, refresh, second factor),
  /// so the profile is reloaded with the new assurance level.
  final String? accessToken;
  final String? email;

  /// The user came in through a "Forgot password?" link and has not chosen the
  /// new password yet.
  final bool choosingPassword;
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
/// Passwords go straight to Supabase Auth, which keeps only a hash. The app
/// never stores or logs one; it keeps the session, so people stay signed in.
abstract interface class AuthRepository {
  Stream<AuthSnapshot> authChanges();

  Future<void> logIn({required String email, required String password});

  /// Creates an account, which has no roles until an admin gives it some.
  /// Returns false when the project wants the email confirmed first, so the
  /// user is not signed in yet.
  Future<bool> createAccount({required String email, required String password});

  /// Emails a link that signs in and asks for a new password.
  Future<void> sendPasswordLink(String email);

  /// Sets the signed-in user's password.
  Future<void> setPassword(String password);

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
