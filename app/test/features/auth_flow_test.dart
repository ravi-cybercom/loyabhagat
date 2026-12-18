import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';

import '../support/fakes.dart';
import '../support/pump.dart';

void main() {
  testWidgets('signed-out users see the sign-in screen', (tester) async {
    await pumpFullApp(tester, auth: FakeAuthRepository());
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('Google button starts Google sign-in', (tester) async {
    final auth = FakeAuthRepository();
    await pumpFullApp(tester, auth: auth);
    await tester.tap(find.byKey(const Key('google')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['google']);
  });

  testWidgets('email code sign-in leads into the app', (tester) async {
    final auth = FakeAuthRepository(profile: profileWith());
    await pumpFullApp(tester, auth: auth);

    await tester.enterText(find.byKey(const Key('email')), 'not-an-email');
    await tester.tap(find.byKey(const Key('send-code')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.enterText(
      find.byKey(const Key('email')),
      ' Asha@Example.org ',
    );
    await tester.tap(find.byKey(const Key('send-code')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['send:asha@example.org']);
    expect(find.textContaining('asha@example.org'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code')), '123');
    await tester.tap(find.byKey(const Key('verify')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the 6-digit code.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.byKey(const Key('verify')));
    await tester.pumpAndSettle();
    expect(auth.calls.last, 'verify:asha@example.org:123456');
    expect(find.text('Jay Swaminarayan, Asha Patel'), findsOneWidget);
  });

  testWidgets('a wrong email code shows the error', (tester) async {
    final auth = FakeAuthRepository()
      ..verifyError = const AppException('Token has expired or is invalid');
    await pumpFullApp(tester, auth: auth);
    await tester.enterText(find.byKey(const Key('email')), 'a@b.org');
    await tester.tap(find.byKey(const Key('send-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code')), '000000');
    await tester.tap(find.byKey(const Key('verify')));
    await tester.pumpAndSettle();
    expect(find.text('Token has expired or is invalid'), findsOneWidget);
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
    await tester.tap(find.byKey(const Key('menu-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(auth.calls, contains('signOut'));
    expect(find.text('Continue with Google'), findsOneWidget);
  });
}
