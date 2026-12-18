import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/app.dart';
import 'package:loya_bhagat/core/address/address_providers.dart';
import 'package:loya_bhagat/core/admin/admin_providers.dart';
import 'package:loya_bhagat/core/audit/audit_providers.dart';
import 'package:loya_bhagat/core/auth/auth_providers.dart';
import 'package:loya_bhagat/core/auth/user_profile.dart';
import 'package:loya_bhagat/core/dashboard/dashboard_providers.dart';
import 'package:loya_bhagat/core/deletion/deletion_providers.dart';
import 'package:loya_bhagat/core/devotee/devotee_providers.dart';
import 'package:loya_bhagat/core/family/family_providers.dart';
import 'package:loya_bhagat/core/geo/geo_providers.dart';
import 'package:loya_bhagat/core/import/import_providers.dart';
import 'package:loya_bhagat/core/import/spreadsheet_reader.dart';
import 'package:loya_bhagat/core/lifecycle/lifecycle_providers.dart';
import 'package:loya_bhagat/core/lookups/lookups_providers.dart';
import 'package:loya_bhagat/core/map/location_service.dart';
import 'package:loya_bhagat/core/map/map_providers.dart';
import 'package:loya_bhagat/core/photo/photo_providers.dart';
import 'package:loya_bhagat/core/requests/request_providers.dart';
import 'package:loya_bhagat/core/settings/settings_providers.dart';
import 'package:loya_bhagat/features/import/import_screens.dart';
import 'package:loya_bhagat/features/map/devotee_map.dart';
import 'package:loya_bhagat/features/map/picker_map.dart';

import 'fake_addresses.dart';
import 'fake_audit.dart';

import 'fake_dashboard.dart';
import 'fake_deletion.dart';
import 'fake_devotees.dart';
import 'fake_family.dart';
import 'fake_geo.dart';
import 'fake_import.dart';
import 'fake_lifecycle.dart';
import 'fake_lookups.dart';
import 'fake_map.dart';
import 'fake_photos.dart';
import 'fake_requests.dart';
import 'fakes.dart';

/// Pumps the whole app against fake repositories.
Future<void> pumpFullApp(
  WidgetTester tester, {
  required FakeAuthRepository auth,
  FakeAdminRepository? admin,
  FakeGeoRepository? geo,
  FakeDevoteeRepository? devotees,
  FakeAddressRepository? addresses,
  FakeLocationService? location,
  FakePhotoRepository? photos,
  FakePhotoPicker? picker,
  FakeLifecycleRepository? lifecycle,
  FakeLookupsRepository? lookups,
  FakeFamilyRepository? family,
  FakeRequestRepository? requests,
  FakeMapRepository? map,
  FakeDashboardRepository? dashboard,
  FakeImportRepository? imports,
  FakeImportFileService? importFiles,
  FakeAuditRepository? audit,
  FakeSettingsRepository? settings,
  FakeDeletionRepository? deletion,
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
        addressRepositoryProvider.overrideWithValue(
          addresses ?? FakeAddressRepository(),
        ),
        locationServiceProvider.overrideWithValue(
          location ?? FakeLocationService(),
        ),
        pickerMapBuilderProvider.overrideWithValue(fakePickerMap),
        photoRepositoryProvider.overrideWithValue(
          photos ?? FakePhotoRepository(),
        ),
        photoPickerProvider.overrideWithValue(picker ?? FakePhotoPicker()),
        photoPreparerProvider.overrideWithValue(fakePrepare),
        lifecycleRepositoryProvider.overrideWithValue(
          lifecycle ?? FakeLifecycleRepository(),
        ),
        lookupsRepositoryProvider.overrideWithValue(
          lookups ?? FakeLookupsRepository(),
        ),
        familyRepositoryProvider.overrideWithValue(
          family ?? FakeFamilyRepository(),
        ),
        requestRepositoryProvider.overrideWithValue(
          requests ?? FakeRequestRepository(),
        ),
        mapRepositoryProvider.overrideWithValue(map ?? FakeMapRepository()),
        devoteeMapBuilderProvider.overrideWithValue(fakeDevoteeMap),
        dashboardRepositoryProvider.overrideWithValue(
          dashboard ?? FakeDashboardRepository(),
        ),
        importRepositoryProvider.overrideWithValue(
          imports ?? FakeImportRepository(),
        ),
        importFileServiceProvider.overrideWithValue(
          importFiles ?? FakeImportFileService(),
        ),
        spreadsheetReaderProvider.overrideWithValue(
          (s) async => readSpreadsheet(s),
        ),
        auditRepositoryProvider.overrideWithValue(
          audit ?? FakeAuditRepository(),
        ),
        settingsRepositoryProvider.overrideWithValue(
          settings ?? FakeSettingsRepository(),
        ),
        deletionRepositoryProvider.overrideWithValue(
          deletion ?? FakeDeletionRepository(),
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
  FakeAddressRepository? addresses,
  FakeLocationService? location,
  FakePhotoRepository? photos,
  FakePhotoPicker? picker,
  FakeLifecycleRepository? lifecycle,
  FakeLookupsRepository? lookups,
  FakeFamilyRepository? family,
  FakeRequestRepository? requests,
  FakeMapRepository? map,
  FakeDashboardRepository? dashboard,
  FakeImportRepository? imports,
  FakeImportFileService? importFiles,
  FakeAuditRepository? audit,
  FakeSettingsRepository? settings,
  FakeDeletionRepository? deletion,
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
    addresses: addresses,
    location: location,
    photos: photos,
    picker: picker,
    lifecycle: lifecycle,
    lookups: lookups,
    family: family,
    requests: requests,
    map: map,
    dashboard: dashboard,
    imports: imports,
    importFiles: importFiles,
    audit: audit,
    settings: settings,
    deletion: deletion,
  );
  return auth;
}
