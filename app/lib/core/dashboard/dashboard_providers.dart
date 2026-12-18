import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../devotee/devotee_search.dart';
import 'dashboard_models.dart';
import 'dashboard_repository.dart';
import 'supabase_dashboard_repository.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => SupabaseDashboardRepository(Supabase.instance.client),
);

/// Dashboard counts keyed by the filters as sent ([dashboardKey]), so the
/// dashboard and a report detail share one answer.
final dashboardStatsProvider = FutureProvider.autoDispose
    .family<DashboardStats, String>(
      (ref, key) => ref
          .watch(dashboardRepositoryProvider)
          .stats(
            DevoteeFilters.fromJson(
              Map<String, dynamic>.from(jsonDecode(key) as Map),
            ),
          ),
    );

String dashboardKey(DevoteeFilters f) => jsonEncode(f.toJson());
