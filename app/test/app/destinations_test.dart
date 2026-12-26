import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/destinations.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';

List<String> pathsFor(Set<String> codes) =>
    destinationsFor(PermissionSet(codes)).map((d) => d.path).toList();

void main() {
  test('user with no permissions sees only Home and Menu', () {
    expect(pathsFor({}), ['/home', '/menu']);
  });

  test('devotee sees Home, My family, Family tree and Menu', () {
    expect(pathsFor({Permission.selfRead, Permission.selfFamilyRead}), [
      '/home',
      '/my-family',
      '/family-tree',
      '/menu',
    ]);
  });

  test('admin sees all staff tabs and not My family', () {
    expect(
      pathsFor({
        Permission.devoteeRead,
        Permission.familyRead,
        Permission.mapView,
        Permission.locationViewCoordinates,
        Permission.selfFamilyRead,
      }),
      ['/home', '/devotees', '/family-tree', '/map', '/menu'],
    );
  });

  test('map needs both map and coordinates permission (BR-42)', () {
    expect(pathsFor({Permission.mapView}), ['/home', '/menu']);
    expect(pathsFor({Permission.locationViewCoordinates}), ['/home', '/menu']);
    expect(pathsFor({Permission.mapView, Permission.locationViewCoordinates}), [
      '/home',
      '/map',
      '/menu',
    ]);
  });

  test('editor without map permission does not see Map', () {
    expect(pathsFor({Permission.devoteeRead, Permission.familyRead}), [
      '/home',
      '/devotees',
      '/family-tree',
      '/menu',
    ]);
  });
}
