import 'package:loya_bhagat/core/dashboard/dashboard_models.dart';
import 'package:loya_bhagat/core/dashboard/dashboard_repository.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';

/// Counts for the dashboard tests. Hidden parts are left out with [admin]
/// false, as the database does for an Editor.
DashboardStats sampleStats({bool admin = true, int branches = 2}) =>
    DashboardStats.fromJson({
      'total': 1234,
      'male': 600,
      'female': 634,
      'deceased': 12,
      'families': 400,
      'branches': branches,
      'cities': 9,
      'countries': 2,
      'owned': 700,
      'rented': 300,
      'outside_home_city': 55,
      'temporary_address': 40,
      'association': admin
          ? {
              'active': 1100,
              'inactive': 80,
              'temporarily_away': 30,
              'under_review': 24,
            }
          : null,
      'pending_registrations': admin ? 7 : null,
      'age_groups': [
        {'key': '0-17', 'min': 0, 'max': 17, 'count': 200},
        {'key': '18-30', 'min': 18, 'max': 30, 'count': 300},
        {'key': '31-45', 'min': 31, 'max': 45, 'count': 250},
        {'key': '46-60', 'min': 46, 'max': 60, 'count': 250},
        {'key': '61+', 'min': 61, 'max': 130, 'count': 200},
        {'key': 'unknown', 'min': null, 'max': null, 'count': 34},
      ],
      'by_branch': [
        for (var i = 1; i <= branches; i++)
          {'id': 'b$i', 'name': 'Branch $i', 'name_gu': null, 'count': 100 - i},
      ],
      'by_city': [
        {'id': 'c1', 'name': 'Ahmedabad', 'name_gu': 'અમદાવાદ', 'count': 800},
        {'id': 'c2', 'name': 'Surat', 'name_gu': null, 'count': 300},
      ],
      'by_category': admin
          ? [
              {'id': 'k1', 'name': 'Good', 'name_gu': null, 'count': 50},
            ]
          : null,
      'by_seva': [
        {'id': 's1', 'name': 'Kitchen', 'name_gu': null, 'count': 20},
      ],
      'by_sant': [
        {'id': 'n1', 'name': 'Sant One', 'name_gu': null, 'count': 15},
      ],
      'by_ownership': [
        {'key': 'owned', 'count': 700},
        {'key': 'rented', 'count': 300},
      ],
      'trend': [
        for (var m = 1; m <= 12; m++)
          {'month': '2026-${m.toString().padLeft(2, '0')}', 'count': m},
      ],
    });

class FakeDashboardRepository implements DashboardRepository {
  FakeDashboardRepository({DashboardStats? result, this.error})
    : result = result ?? sampleStats();

  DashboardStats result;
  Object? error;

  /// The filters of every request, oldest first.
  final requests = <DevoteeFilters>[];

  @override
  Future<DashboardStats> stats(DevoteeFilters filters) async {
    requests.add(filters);
    if (error != null) throw error!;
    return result;
  }
}
