import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';

import '../support/fakes.dart';
import '../support/pump.dart';

FakeAdminRepository adminRepo() => FakeAdminRepository(
  users: [
    adminUser(),
    adminUser(
      id: 'x2',
      name: 'Meena Desai',
      email: 'meena@example.org',
      active: false,
      roles: [],
    ),
  ],
  roles: [adminRole, editorRole],
  permissions: permissionCatalog,
);

Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.text('Menu'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('menu hides admin tools without permission', (tester) async {
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await openMenu(tester);
    expect(find.byKey(const Key('menu-users')), findsNothing);
    expect(find.byKey(const Key('menu-roles')), findsNothing);
  });

  testWidgets('users list, search and invite', (tester) async {
    final repo = adminRepo();
    await pumpSignedIn(tester, {Permission.userManage}, admin: repo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-users')));
    await tester.pumpAndSettle();

    expect(find.text('Ravi Shah'), findsOneWidget);
    expect(find.text('Meena Desai'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, 'meena');
    await tester.pumpAndSettle();
    expect(find.text('Ravi Shah'), findsNothing);

    await tester.tap(find.byKey(const Key('invite')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('invite-email')),
      'New@Example.org',
    );
    await tester.tap(find.text('Editor'));
    await tester.tap(find.byKey(const Key('invite-submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['invite:new@example.org:editor']);
    expect(find.textContaining('can now sign in'), findsOneWidget);
  });

  testWidgets('change roles and turn an account off', (tester) async {
    final repo = adminRepo();
    await pumpSignedIn(tester, {Permission.userManage}, admin: repo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-users')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ravi Shah'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('role-admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(
      repo.calls.last,
      'roles:00000000-0000-0000-0000-0000000000b4:admin,editor',
    );

    await tester.tap(find.byKey(const Key('user-active')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('disable-reason')),
      'moved away',
    );
    await tester.tap(find.text('Disable'));
    await tester.pumpAndSettle();
    expect(
      repo.calls.last,
      'active:00000000-0000-0000-0000-0000000000b4:false:moved away',
    );
  });

  testWidgets('a database refusal is shown to the admin', (tester) async {
    final repo = adminRepo()
      ..failWith = const AppException(
        'you cannot remove your own admin role',
        code: '42501',
      );
    await pumpSignedIn(tester, {Permission.userManage}, admin: repo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-users')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ravi Shah'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('role-editor')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(find.text('you cannot remove your own admin role'), findsOneWidget);
  });

  testWidgets('create a role and edit its permissions', (tester) async {
    final repo = adminRepo();
    await pumpSignedIn(tester, {Permission.roleManage}, admin: repo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-roles')));
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Editor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('create-role')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('role-code')), 'Bad Code');
    await tester.enterText(find.byKey(const Key('role-name')), 'Viewer');
    await tester.tap(find.byKey(const Key('role-create-submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    await tester.enterText(find.byKey(const Key('role-code')), 'viewer');
    await tester.tap(find.byKey(const Key('role-create-submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['createRole:viewer:Viewer:false']);
  });

  testWidgets('the admin role permissions are locked', (tester) async {
    final repo = adminRepo();
    await pumpSignedIn(tester, {Permission.roleManage}, admin: repo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-roles')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();
    expect(
      find.text('The Admin role always has every permission.'),
      findsOneWidget,
    );
  });

  testWidgets('editing a role saves its permissions', (tester) async {
    final repo = adminRepo();
    await pumpSignedIn(tester, {Permission.roleManage}, admin: repo);
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('menu-roles')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('perm-dashboard.view')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('perm-dashboard.view')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('role-save')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('role-save')));
    await tester.pumpAndSettle();
    expect(repo.calls, [
      'updateRole:editor:Editor:false',
      'rolePerms:editor:dashboard.view,devotee.read',
    ]);
  });
}
