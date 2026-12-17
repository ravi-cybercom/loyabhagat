import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/app.dart';
import 'package:loya_bhagat/core/admin/admin_providers.dart';
import 'package:loya_bhagat/core/auth/auth_providers.dart';
import 'package:loya_bhagat/core/auth/user_profile.dart';
import 'package:loya_bhagat/core/devotee/devotee_providers.dart';
import 'package:loya_bhagat/core/geo/geo_providers.dart';

import 'fake_devotees.dart';
import 'fake_geo.dart';
import 'fakes.dart';

/// Pumps the whole app against fake repositories.
Future<void> pumpFullApp(
  WidgetTester tester, {
  required FakeAuthRepository auth,
  FakeAdminRepository? admin,
  FakeGeoRepository? geo,
  FakeDevoteeRepository? devotees,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        adminRepositoryProvider.overrideWithValue(
          admin ?? FakeAdminRepository(),
        ),
        geoRepositoryProvider.overrideWithValue(geo ?? FakeGeoRepository()),
        devoteeRepositoryProvider.overrideWithValue(
          devotees ?? FakeDevoteeRepository(),
        ),
      ],
      child: const LoyaBhagatApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// A signed-in user with these permissions (no second factor needed).
Future<FakeAuthRepository> pumpSignedIn(
  WidgetTester tester,
  Set<String> permissions, {
  FakeAdminRepository? admin,
  FakeGeoRepository? geo,
  FakeDevoteeRepository? devotees,
  UserProfile? profile,
}) async {
  final auth = FakeAuthRepository(
    signedIn: true,
    profile: profile ?? profileWith(permissions: permissions),
  );
  await pumpFullApp(
    tester,
    auth: auth,
    admin: admin,
    geo: geo,
    devotees: devotees,
  );
  return auth;
}
