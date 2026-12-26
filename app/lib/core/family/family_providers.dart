import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'family_models.dart';
import 'family_repository.dart';
import 'supabase_family_repository.dart';

final familyRepositoryProvider = Provider<FamilyRepository>(
  (ref) => SupabaseFamilyRepository(Supabase.instance.client),
);

/// Relationship types; the argument says whether switched-off ones are
/// included (for admins).
final relationshipTypesProvider = FutureProvider.autoDispose
    .family<List<RelationshipType>, bool>(
      (ref, all) => ref
          .watch(familyRepositoryProvider)
          .relationshipTypes(includeInactive: all),
    );

final devoteeFamilyProvider = FutureProvider.autoDispose
    .family<DevoteeFamily, String>(
      (ref, id) => ref.watch(familyRepositoryProvider).devoteeFamily(id),
    );
