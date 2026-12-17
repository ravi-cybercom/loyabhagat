import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/app/destinations.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';

List<String> pathsFor(Set<String> codes) =>
    destinationsFor(PermissionSet(codes)).map((d) => d.path).toList();

void main() {
  test('user with no permissions sees only Home and Menu', () {
    expect(pathsFor({}), ['/home', '/menu']);
  });

  test('devotee sees Home, My family and Menu', () {
    expect(pathsFor({Permission.selfRead, Permission.selfFamilyRead}), [
      '/home',
      '/my-family',
      '/menu',
    ]);
  });

  test('admin sees all staff tabs and not My family', () {
    expect(
      pathsFor({
        Permission.devoteeRead,
        Permission.familyRead,
        Permission.mapView,
        Permission.selfFamilyRead,
      }),
      ['/home', '/devotees', '/families', '/map', '/menu'],
    );
  });

  test('editor without map permission does not see Map', () {
    expect(pathsFor({Permission.devoteeRead, Permission.familyRead}), [
      '/home',
      '/devotees',
      '/families',
      '/menu',
    ]);
  });
}
