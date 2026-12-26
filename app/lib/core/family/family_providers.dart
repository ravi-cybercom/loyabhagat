import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_providers.dart';
import 'family_models.dart';
import 'family_repository.dart';
import 'family_tree.dart';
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

/// The family tree around a devotee; null is the signed-in devotee's own.
final familyTreeProvider = FutureProvider.autoDispose
    .family<FamilyTree, String?>((ref, id) {
      final repository = ref.watch(familyRepositoryProvider);
      return id == null ? repository.myFamilyTree() : repository.familyTree(id);
    });

/// The devotee whose tree staff looked at last, so the tab opens there again.
/// Forgotten when another user signs in.
class LastTree extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(profileProvider.select((p) => p.value?.userId));
    return null;
  }

  void show(String id) => state = id;
}

final lastTreeProvider = NotifierProvider<LastTree, String?>(LastTree.new);
