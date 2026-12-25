import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/router.dart';
import 'package:loya_bhagat/core/auth/gate.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';

import '../support/fakes.dart';

Gate gate({
  bool authLoading = false,
  bool signedIn = true,
  bool profileLoading = false,
  bool profileFailed = false,
  bool withProfile = true,
  bool isActive = true,
  bool mfaRequired = false,
  String aal = 'aal1',
}) => computeGate(
  authLoading: authLoading,
  signedIn: signedIn,
  profileLoading: profileLoading,
  profileFailed: profileFailed,
  profile: withProfile
      ? profileWith(isActive: isActive, mfaRequired: mfaRequired, aal: aal)
      : null,
);

String? go(Gate g, String location, Set<String> permissions) {
  final set = PermissionSet(permissions);
  return redirectFor(
    gate: g,
    location: location,
    permissions: set,
    tabAllowed: (l) => tabAllowedFor(set, l),
  );
}

void main() {
  group('computeGate', () {
    test('loading while the session is unknown', () {
      expect(gate(authLoading: true), Gate.loading);
    });
    test('signed out', () => expect(gate(signedIn: false), Gate.signedOut));
    test('loading while the profile loads', () {
      expect(gate(withProfile: false, profileLoading: true), Gate.loading);
    });
    test('error when the profile fails', () {
      expect(gate(withProfile: false, profileFailed: true), Gate.error);
    });
    test(
      'inactive account',
      () => expect(gate(isActive: false), Gate.inactive),
    );
    test('admin without second factor', () {
      expect(gate(mfaRequired: true), Gate.needsSecondFactor);
    });
    test('admin with second factor', () {
      expect(gate(mfaRequired: true, aal: 'aal2'), Gate.ready);
    });
    test('editor needs no second factor', () => expect(gate(), Gate.ready));
    test('inactive wins over second factor', () {
      expect(gate(isActive: false, mfaRequired: true), Gate.inactive);
    });
  });

  group('redirectFor', () {
    test('signed out users always go to sign-in', () {
      expect(go(Gate.signedOut, '/home', {}), '/sign-in');
      expect(
        go(Gate.signedOut, '/menu/users', {Permission.userManage}),
        '/sign-in',
      );
      expect(go(Gate.signedOut, '/sign-in', {}), isNull);
    });
    test('second factor screen until verified', () {
      expect(go(Gate.needsSecondFactor, '/home', {}), '/mfa');
      expect(go(Gate.needsSecondFactor, '/mfa', {}), isNull);
    });
    test('disabled accounts see only the disabled screen', () {
      expect(go(Gate.inactive, '/devotees', {}), '/account-disabled');
    });
    test('ready users leave the sign-in screens', () {
      expect(go(Gate.ready, '/sign-in', {}), '/home');
      expect(go(Gate.ready, '/mfa', {}), '/home');
      expect(go(Gate.ready, '/splash', {}), '/home');
    });
    test('admin screens need their permission', () {
      expect(go(Gate.ready, '/menu/users', {}), '/menu');
      expect(
        go(Gate.ready, '/menu/users/abc', {Permission.roleManage}),
        '/menu',
      );
      expect(
        go(Gate.ready, '/menu/users/abc', {Permission.userManage}),
        isNull,
      );
      expect(go(Gate.ready, '/menu/roles', {Permission.userManage}), '/menu');
      expect(go(Gate.ready, '/menu/roles', {Permission.roleManage}), isNull);
      expect(go(Gate.ready, '/menu/categories', {}), '/menu');
      expect(
        go(Gate.ready, '/menu/categories', {Permission.categoryRead}),
        isNull,
      );
      expect(
        go(Gate.ready, '/menu/sants/x', {Permission.categoryRead}),
        '/menu',
      );
      expect(go(Gate.ready, '/menu/sants/x', {Permission.santManage}), isNull);
      expect(go(Gate.ready, '/menu/seva', {Permission.santManage}), '/menu');
      expect(go(Gate.ready, '/menu/seva', {Permission.sevaManage}), isNull);
      expect(
        go(Gate.ready, '/menu/deletion-requests', {Permission.devoteeRead}),
        '/menu',
      );
      expect(
        go(Gate.ready, '/menu/deletion-requests', {Permission.devoteeErase}),
        isNull,
      );
      expect(go(Gate.ready, '/menu/delete-account', {}), isNull);
      expect(
        go(Gate.ready, '/menu/geography/x', {Permission.userManage}),
        '/menu',
      );
      expect(
        go(Gate.ready, '/menu/geography/x', {Permission.geographyManage}),
        isNull,
      );
      expect(
        go(Gate.ready, '/menu/branches', {Permission.geographyManage}),
        '/menu',
      );
      expect(
        go(Gate.ready, '/menu/branches', {Permission.branchManage}),
        isNull,
      );
    });
    test('imports need import.run', () {
      expect(
        go(Gate.ready, '/menu/import', {Permission.devoteeCreate}),
        '/menu',
      );
      expect(go(Gate.ready, '/menu/import/new', {}), '/menu');
      expect(go(Gate.ready, '/menu/import', {Permission.importRun}), isNull);
      expect(
        go(Gate.ready, '/menu/import/abc', {Permission.importRun}),
        isNull,
      );
    });
    test('activity log, settings and history need their permission', () {
      expect(
        go(Gate.ready, '/menu/activity', {Permission.userManage}),
        '/menu',
      );
      expect(go(Gate.ready, '/menu/activity', {Permission.auditRead}), isNull);
      expect(go(Gate.ready, '/menu/settings', {Permission.auditRead}), '/menu');
      expect(
        go(Gate.ready, '/menu/settings', {Permission.settingsManage}),
        isNull,
      );
      expect(
        go(Gate.ready, '/devotees/d1/history', {Permission.devoteeRead}),
        '/devotees',
      );
      expect(
        go(Gate.ready, '/devotees/d1/history', {
          Permission.devoteeRead,
          Permission.devoteeHistoryRead,
        }),
        isNull,
      );
    });
    test('family screens need their permission', () {
      const read = Permission.devoteeRead;
      expect(go(Gate.ready, '/families/f1', {read}), '/home');
      expect(go(Gate.ready, '/menu/relationships', {}), '/menu');
      expect(
        go(Gate.ready, '/menu/relationships', {
          Permission.relationshipTypeManage,
        }),
        isNull,
      );
      expect(
        go(Gate.ready, '/devotees/abc/marriage', {read, Permission.familyRead}),
        '/devotees',
      );
      expect(
        go(Gate.ready, '/devotees/abc/marriage', {
          read,
          Permission.familyManage,
        }),
        isNull,
      );
    });
    test('registration and request screens (M11)', () {
      expect(go(Gate.ready, '/home/register', {}), isNull);
      expect(
        go(Gate.ready, '/home/register', {Permission.devoteeRead}),
        '/home',
      );
      expect(go(Gate.ready, '/home/register', {Permission.selfRead}), '/home');
      expect(go(Gate.ready, '/home/request-change', {}), '/home');
      expect(
        go(Gate.ready, '/home/request-change', {
          Permission.selfRead,
          Permission.selfRequestChange,
        }),
        isNull,
      );
      expect(
        go(Gate.ready, '/menu/registrations', {Permission.devoteeRead}),
        '/menu',
      );
      expect(
        go(Gate.ready, '/menu/registrations/r1', {
          Permission.registrationReview,
        }),
        isNull,
      );
      expect(
        go(Gate.ready, '/menu/change-requests/c1', {
          Permission.registrationReview,
        }),
        '/menu',
      );
      expect(
        go(Gate.ready, '/menu/change-requests', {
          Permission.changeRequestReview,
        }),
        isNull,
      );
    });
    test('map screen needs map and coordinates permission (M12)', () {
      const map = Permission.mapView;
      const coords = Permission.locationViewCoordinates;
      expect(go(Gate.ready, '/map', {}), '/home');
      expect(go(Gate.ready, '/map', {map}), '/home');
      expect(go(Gate.ready, '/map', {coords}), '/home');
      expect(go(Gate.ready, '/map', {map, coords}), isNull);
    });
    test('dashboard report and its lists need their permission (M13)', () {
      const dash = Permission.dashboardView;
      const read = Permission.devoteeRead;
      expect(go(Gate.ready, '/home/report/branch', {}), '/home');
      expect(go(Gate.ready, '/home/report/branch', {dash}), isNull);
      expect(go(Gate.ready, '/home/devotees', {dash}), '/home');
      expect(go(Gate.ready, '/home/devotees', {dash, read}), isNull);
    });
    test('tabs need their permission', () {
      expect(go(Gate.ready, '/devotees', {}), '/home');
      expect(go(Gate.ready, '/devotees', {Permission.devoteeRead}), isNull);
      expect(go(Gate.ready, '/menu', {}), isNull);
    });
    test('adding and editing devotees need their permission', () {
      const read = Permission.devoteeRead;
      expect(go(Gate.ready, '/devotees/new', {read}), '/devotees');
      expect(
        go(Gate.ready, '/devotees/new', {read, Permission.devoteeCreate}),
        isNull,
      );
      expect(go(Gate.ready, '/devotees/abc', {read}), isNull);
      expect(go(Gate.ready, '/devotees/abc/edit', {read}), '/devotees');
      expect(
        go(Gate.ready, '/devotees/abc/edit', {read, Permission.devoteeUpdate}),
        isNull,
      );
      expect(go(Gate.ready, '/devotees/new', {}), '/home');
      for (final path in [
        '/devotees/abc/addresses/new',
        '/devotees/abc/addresses/a1/change',
        '/devotees/abc/addresses/a1/edit',
      ]) {
        expect(go(Gate.ready, path, {read}), '/devotees');
        expect(go(Gate.ready, path, {read, Permission.devoteeUpdate}), isNull);
      }
    });
  });
}
