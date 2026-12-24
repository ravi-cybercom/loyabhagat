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

/// The family list for a search text and branch.
final familyListProvider = FutureProvider.autoDispose
    .family<FamilyPage, ({String query, String? branchId})>(
      (ref, k) => ref
          .watch(familyRepositoryProvider)
          .families(
            query: k.query.isEmpty ? null : k.query,
            branchId: k.branchId,
            limit: 100,
          ),
    );

/// The first [pages] pages of the family list, for the Families tab.
final familyPagesProvider = FutureProvider.autoDispose
    .family<FamilyPage, ({String query, String? branchId, int pages})>((
      ref,
      k,
    ) async {
      final repo = ref.watch(familyRepositoryProvider);
      final items = <FamilySummary>[];
      var total = 0;
      for (var page = 0; page < k.pages; page++) {
        final part = await repo.families(
          query: k.query.isEmpty ? null : k.query,
          branchId: k.branchId,
          limit: familyPageSize,
          offset: page * familyPageSize,
        );
        items.addAll(part.items);
        if (page == 0) total = part.total;
        if (items.length >= total || part.items.isEmpty) break;
      }
      return FamilyPage(items: items, total: total);
    });

const familyPageSize = 100;

/// A family seen from one of its members (the head when null).
final familyDetailProvider = FutureProvider.autoDispose
    .family<FamilyDetail, ({String id, String? forDevoteeId})>(
      (ref, k) => ref
          .watch(familyRepositoryProvider)
          .family(k.id, forDevoteeId: k.forDevoteeId),
    );
