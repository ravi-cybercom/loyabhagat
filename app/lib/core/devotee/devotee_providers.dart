import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'devotee_models.dart';
import 'devotee_repository.dart';
import 'devotee_search.dart';
import 'supabase_devotee_repository.dart';

final devoteeRepositoryProvider = Provider<DevoteeRepository>(
  (ref) => SupabaseDevoteeRepository(Supabase.instance.client),
);

final devoteeDetailProvider = FutureProvider.autoDispose
    .family<DevoteeDetail, String>(
      (ref, id) => ref.watch(devoteeRepositoryProvider).get(id),
    );

final languagesProvider = FutureProvider.autoDispose<List<LanguageOption>>(
  (ref) => ref.watch(devoteeRepositoryProvider).languages(),
);

final myBranchesProvider = FutureProvider.autoDispose<List<BranchOption>>(
  (ref) => ref.watch(devoteeRepositoryProvider).myBranches(),
);

final savedFiltersProvider = FutureProvider.autoDispose<List<SavedFilter>>(
  (ref) => ref.watch(devoteeRepositoryProvider).savedFilters(),
);
