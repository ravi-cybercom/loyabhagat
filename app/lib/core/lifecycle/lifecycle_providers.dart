import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'lifecycle_models.dart';
import 'lifecycle_repository.dart';
import 'supabase_lifecycle_repository.dart';

final lifecycleRepositoryProvider = Provider<LifecycleRepository>(
  (ref) => SupabaseLifecycleRepository(Supabase.instance.client),
);

final lifeStatusProvider = FutureProvider.autoDispose
    .family<LifeStatusInfo, String>(
      (ref, id) => ref.watch(lifecycleRepositoryProvider).lifeStatus(id),
    );

final adminSectionProvider = FutureProvider.autoDispose
    .family<AdminSection, String>(
      (ref, id) => ref.watch(lifecycleRepositoryProvider).adminSection(id),
    );
