import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'lookups_models.dart';
import 'lookups_repository.dart';
import 'supabase_lookups_repository.dart';

final lookupsRepositoryProvider = Provider<LookupsRepository>(
  (ref) => SupabaseLookupsRepository(Supabase.instance.client),
);

/// Categories; the argument says whether switched-off ones are included.
final categoriesProvider = FutureProvider.autoDispose
    .family<List<Category>, bool>(
      (ref, all) =>
          ref.watch(lookupsRepositoryProvider).categories(includeInactive: all),
    );

final santsProvider = FutureProvider.autoDispose.family<List<Sant>, bool>(
  (ref, all) =>
      ref.watch(lookupsRepositoryProvider).sants(includeInactive: all),
);

final santBranchHistoryProvider = FutureProvider.autoDispose
    .family<List<SantBranch>, String>(
      (ref, id) => ref.watch(lookupsRepositoryProvider).santBranchHistory(id),
    );

final sevaTypesProvider = FutureProvider.autoDispose
    .family<List<SevaType>, bool>(
      (ref, all) =>
          ref.watch(lookupsRepositoryProvider).sevaTypes(includeInactive: all),
    );

final devoteeCategoryProvider = FutureProvider.autoDispose
    .family<CategoryInfo?, String>(
      (ref, id) => ref.watch(lookupsRepositoryProvider).devoteeCategory(id),
    );

final devoteeSantSevaProvider = FutureProvider.autoDispose
    .family<SantSevaInfo, String>(
      (ref, id) => ref.watch(lookupsRepositoryProvider).devoteeSantSeva(id),
    );

/// The bytes of a Sant photo file. A new photo gets a new name, so a
/// downloaded file stays valid.
final santPhotoBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, String>(
      (ref, path) => ref.watch(lookupsRepositoryProvider).santPhoto(path),
    );
