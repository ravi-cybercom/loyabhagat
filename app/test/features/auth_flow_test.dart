import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/auth_repository.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';

import '../support/fakes.dart';
import '../support/pump.dart';

void main() {
  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.byKey(const Key('email')), email);
    await tester.enterText(find.byKey(const Key('password')), password);
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('signed-out users see the login screen', (tester) async {
    await pumpFullApp(tester, auth: FakeAuthRepository());
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('email and password lead into the app', (tester) async {
    final auth = FakeAuthRepository(profile: profileWith());
    await pumpFullApp(tester, auth: auth);

    await fill(tester, 'not-an-email', 'secret');
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await fill(tester, 'a@b.org', '');
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await fill(tester, ' Asha@Example.org ', 'Secret 1');
    expect(auth.calls, ['login:asha@example.org:Secret 1']);
    expect(find.text('Jay Swaminarayan, Asha Patel'), findsOneWidget);
  });

  testWidgets('a wrong password says what to do', (tester) async {
    final auth = FakeAuthRepository()
      ..verifyError = const AppException(
        'Invalid login credentials',
        code: 'invalid_credentials',
      );
    await pumpFullApp(tester, auth: auth);
    await fill(tester, 'a@b.org', 'wrong');
    expect(
      find.textContaining('email or password is not right'),
      findsOneWidget,
    );
    expect(find.text('Invalid login credentials'), findsNothing);
  });

  testWidgets('the password can be shown', (tester) async {
    await pumpFullApp(tester, auth: FakeAuthRepository());
    bool hidden() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(const Key('password')),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(hidden(), isFalse);
  });

  testWidgets('a new account goes straight in', (tester) async {
    final auth = FakeAuthRepository(profile: profileWith());
    await pumpFullApp(tester, auth: auth);
    await tapKey(tester, 'switch-mode');
    await fill(tester, 'new@b.org', 'short');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(auth.calls, isEmpty);
    await fill(tester, 'new@b.org', 'long enough');
    expect(auth.calls, ['create:new@b.org:long enough']);
    expect(find.text('Join as a devotee'), findsOneWidget);
  });

  testWidgets('a new account may need its email confirmed', (tester) async {
    final auth = FakeAuthRepository()..confirmsEmail = true;
    await pumpFullApp(tester, auth: auth);
    await tapKey(tester, 'switch-mode');
    await fill(tester, 'new@b.org', 'long enough');
    expect(find.textContaining('Tap its link once'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('forgot password emails a link', (tester) async {
    final auth = FakeAuthRepository();
    await pumpFullApp(tester, auth: auth);
    await tester.enterText(find.byKey(const Key('email')), 'a@b.org');
    await tapKey(tester, 'forgot-password');
    expect(find.byKey(const Key('password')), findsNothing);
    await tapKey(tester, 'submit');
    expect(auth.calls, ['link:a@b.org']);
    expect(find.textContaining('We sent an email to a@b.org'), findsOneWidget);
  });

  testWidgets('the emailed link asks for the new password first', (
    tester,
  ) async {
    final auth = FakeAuthRepository(profile: profileWith());
    await pumpFullApp(tester, auth: auth);
    auth.emit(
      const AuthSnapshot(
        signedIn: true,
        accessToken: 'link',
        choosingPassword: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set a new password'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('new-password')), 'long one 1');
    await tester.enterText(
      find.byKey(const Key('repeat-password')),
      'long one 2',
    );
    await tapKey(tester, 'save-password');
    expect(find.text('The two passwords are not the same.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.enterText(
      find.byKey(const Key('repeat-password')),
      'long one 1',
    );
    await tapKey(tester, 'save-password');
    expect(auth.calls, ['password:long one 1']);
    expect(find.text('Jay Swaminarayan, Asha Patel'), findsOneWidget);
  });

  testWidgets('an admin gives the authenticator code before a new password', (
    tester,
  ) async {
    final auth = FakeAuthRepository(
      profile: profileWith(roles: ['admin'], mfaRequired: true),
    )..verifiedFactor = 'f-1';
    await pumpFullApp(tester, auth: auth);
    auth.emit(
      const AuthSnapshot(
        signedIn: true,
        accessToken: 'link',
        choosingPassword: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Two-step verification'), findsOneWidget);

    auth
      ..profile = profileWith(roles: ['admin'], mfaRequired: true, aal: 'aal2')
      ..emit(
        const AuthSnapshot(
          signedIn: true,
          accessToken: 'link-2',
          choosingPassword: true,
        ),
      );
    await tester.pumpAndSettle();
    expect(find.text('Set a new password'), findsOneWidget);
  });

  testWidgets('the menu changes the password', (tester) async {
    final auth = await pumpSignedIn(tester, {'self.read'});
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'menu-change-password');
    for (final key in ['new-password', 'repeat-password']) {
      await tester.enterText(find.byKey(Key(key)), 'long enough');
    }
    await tapKey(tester, 'save-password');
    expect(auth.calls, contains('password:long enough'));
    expect(find.text('Password saved'), findsOneWidget);
    expect(find.byKey(const Key('menu-sign-out')), findsOneWidget);
  });

  testWidgets('a new account without roles is offered registration (M11)', (
    tester,
  ) async {
    await pumpFullApp(
      tester,
      auth: FakeAuthRepository(signedIn: true, profile: profileWith()),
    );
    expect(find.text('Join as a devotee'), findsOneWidget);
    expect(find.byKey(const Key('reg-start')), findsOneWidget);
  });

  testWidgets('admin without authenticator is asked to set one up', (
    tester,
  ) async {
    final auth = FakeAuthRepository(
      signedIn: true,
      profile: profileWith(roles: ['admin'], mfaRequired: true),
    );
    await pumpFullApp(tester, auth: auth);

    expect(find.text('Two-step verification'), findsOneWidget);
    expect(find.byKey(const Key('totp-secret')), findsOneWidget);
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('totp-code')), '654321');
    await tester.tap(find.byKey(const Key('totp-verify')));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('totp:f-new:654321'));

    // Supabase issues an aal2 session after the code is accepted.
    auth
      ..profile = profileWith(
        roles: ['admin'],
        mfaRequired: true,
        aal: 'aal2',
        permissions: {'user.manage'},
      )
      ..emit(const AuthSnapshotForTest('t2'));
    await tester.pumpAndSettle();
    expect(find.text('Two-step verification'), findsNothing);
    expect(find.text('Home'), findsWidgets);
  });

  testWidgets('admin with an authenticator only enters the code', (
    tester,
  ) async {
    final auth = FakeAuthRepository(
      signedIn: true,
      profile: profileWith(roles: ['admin'], mfaRequired: true),
    )..verifiedFactor = 'f-1';
    await pumpFullApp(tester, auth: auth);
    expect(find.byKey(const Key('totp-secret')), findsNothing);
    expect(auth.calls, isNot(contains('enroll')));
    expect(
      find.text('Enter the 6-digit code from your authenticator app.'),
      findsOneWidget,
    );
  });

  testWidgets('a turned-off account sees only the notice', (tester) async {
    await pumpFullApp(
      tester,
      auth: FakeAuthRepository(
        signedIn: true,
        profile: profileWith(isActive: false),
      ),
    );
    expect(find.text('Account turned off'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('sign out from the menu returns to sign-in', (tester) async {
    final auth = await pumpSignedIn(tester, {'self.read'});
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('menu-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(auth.calls, contains('signOut'));
    expect(find.text('Log in'), findsOneWidget);
  });
}
