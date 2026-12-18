import '../devotee/devotee_search.dart';
import 'dashboard_models.dart';

/// The dashboard (M13). The database counts only devotees in the user's
/// areas, with the same filters as the devotee list.
abstract interface class DashboardRepository {
  Future<DashboardStats> stats(DevoteeFilters filters);
}
