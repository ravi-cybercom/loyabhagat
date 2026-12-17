import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'geo_models.dart';
import 'geo_repository.dart';
import 'supabase_geo_repository.dart';

final geoRepositoryProvider = Provider<GeoRepository>(
  (ref) => SupabaseGeoRepository(Supabase.instance.client),
);

/// Places directly under a parent (null for countries), turned-off ones
/// included so managers can turn them back on.
final geoChildrenProvider = FutureProvider.autoDispose
    .family<List<GeoUnit>, String?>(
      (ref, parentId) => ref
          .watch(geoRepositoryProvider)
          .children(parentId, includeInactive: true),
    );

final geoAncestorsProvider = FutureProvider.autoDispose
    .family<List<GeoCrumb>, String>(
      (ref, id) => ref.watch(geoRepositoryProvider).ancestors(id),
    );

/// All branches, archived ones included.
final branchesProvider = FutureProvider.autoDispose<List<Branch>>(
  (ref) => ref.watch(geoRepositoryProvider).branches(includeInactive: true),
);

final coverageHistoryProvider = FutureProvider.autoDispose
    .family<List<BranchCoverage>, String>(
      (ref, branchId) =>
          ref.watch(geoRepositoryProvider).coverageHistory(branchId),
    );

final userScopesProvider = FutureProvider.autoDispose
    .family<List<UserScope>, String>(
      (ref, userId) => ref.watch(geoRepositoryProvider).userScopes(userId),
    );
