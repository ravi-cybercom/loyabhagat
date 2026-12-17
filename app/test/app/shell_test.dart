import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/app.dart';
import 'package:loya_bhagat/core/auth/auth_providers.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';

Future<void> pumpApp(WidgetTester tester, Set<String> permissions) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        permissionsProvider.overrideWithValue(PermissionSet(permissions)),
      ],
      child: const LoyaBhagatApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('staff navigation shows permitted tabs', (tester) async {
    await pumpApp(tester, {
      Permission.devoteeRead,
      Permission.familyRead,
      Permission.mapView,
    });
    expect(find.text('Devotees'), findsOneWidget);
    expect(find.text('Families'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('My family'), findsNothing);
  });

  testWidgets('devotee never sees administrative tabs', (tester) async {
    await pumpApp(tester, {Permission.selfRead, Permission.selfFamilyRead});
    expect(find.text('My family'), findsOneWidget);
    expect(find.text('Devotees'), findsNothing);
    expect(find.text('Map'), findsNothing);
  });

  testWidgets('tapping a tab opens its screen', (tester) async {
    await pumpApp(tester, {Permission.devoteeRead});
    await tester.tap(find.text('Devotees'));
    await tester.pumpAndSettle();
    expect(find.text('Planned in module M4.'), findsOneWidget);
  });
}
