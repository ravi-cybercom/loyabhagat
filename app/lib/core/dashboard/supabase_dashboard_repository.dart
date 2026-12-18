import 'package:supabase_flutter/supabase_flutter.dart';

import '../devotee/devotee_search.dart';
import '../errors/app_exception.dart';
import 'dashboard_models.dart';
import 'dashboard_repository.dart';

class SupabaseDashboardRepository implements DashboardRepository {
  SupabaseDashboardRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<DashboardStats> stats(DevoteeFilters filters) async {
    try {
      return DashboardStats.fromJson(
        await _client.rpc<Map<String, dynamic>>(
          'dashboard_stats',
          params: {'p_filters': filters.toJson()},
        ),
      );
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
