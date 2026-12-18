import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'deletion_models.dart';
import 'deletion_repository.dart';
import 'supabase_deletion_repository.dart';

final deletionRepositoryProvider = Provider<DeletionRepository>(
  (ref) => SupabaseDeletionRepository(Supabase.instance.client),
);

final myDeletionProvider = FutureProvider.autoDispose<MyDeletionRequest?>(
  (ref) => ref.watch(deletionRepositoryProvider).myRequest(),
);

final deletionRequestsProvider = FutureProvider.autoDispose
    .family<List<DeletionRequest>, bool>(
      (ref, done) => ref.watch(deletionRepositoryProvider).list(done: done),
    );

final deletionCountProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(deletionRepositoryProvider).pendingCount(),
);
