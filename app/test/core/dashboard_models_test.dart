import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/dashboard/dashboard_models.dart';

import '../support/fake_dashboard.dart';

void main() {
  test('reads every part of the dashboard answer', () {
    final s = sampleStats();
    expect(s.total, 1234);
    expect(s.outsideHomeCity, 55);
    expect(s.temporaryAddress, 40);
    expect(s.association!.temporarilyAway, 30);
    expect(s.pendingRegistrations, 7);
    expect(s.ageGroups.map((g) => g.key), [
      '0-17',
      '18-30',
      '31-45',
      '46-60',
      '61+',
      'unknown',
    ]);
    expect(s.ageGroups.last.isUnknown, isTrue);
    expect(s.ageGroups[4].isOpenEnded, isTrue);
    expect(s.ageGroups.first.isOpenEnded, isFalse);
    expect(s.byCity.first.nameGu, 'અમદાવાદ');
    expect(s.byCategory!.single.count, 50);
    expect(s.byOwnership.first.key, 'owned');
    expect(s.trend, hasLength(12));
    expect(s.trend.first.month, DateTime(2026));
    expect(s.trend.last.count, 12);
  });

  test('parts the user may not see stay empty', () {
    final s = sampleStats(admin: false);
    expect(s.association, isNull);
    expect(s.pendingRegistrations, isNull);
    expect(s.byCategory, isNull);
  });

  test('a sparse answer reads as zeros', () {
    final s = DashboardStats.fromJson(const {});
    expect(s.total, 0);
    expect(s.byBranch, isEmpty);
    expect(s.trend, isEmpty);
  });
}
