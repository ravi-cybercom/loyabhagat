import 'devotee_models.dart';
import 'devotee_search.dart';

/// Devotee records. The database checks permission and area on every call.
abstract interface class DevoteeRepository {
  Future<DevoteePage> search({
    String query,
    String? branchId,
    bool includeDeceased,
    bool includeArchived,
    int limit,
    int offset,
  });

  /// One page of the devotee list with every filter applied; pass the
  /// previous page's `next` as [after] for the page after it.
  Future<DevoteeFindPage> find(
    DevoteeFilters filters, {
    Map<String, dynamic>? after,
    int limit,
  });

  /// The signed-in user's own saved filter sets.
  Future<List<SavedFilter>> savedFilters();

  /// Saves a new set, or replaces the one with [id]. Returns its id.
  Future<String> saveFilter(String name, DevoteeFilters filters, {String? id});

  Future<void> deleteSavedFilter(String id);

  Future<DevoteeDetail> get(String id);

  Future<String> create(DevoteeDraft draft);

  Future<void> update(String id, DevoteeDraft draft);

  Future<void> changeBranch(
    String id, {
    required String branchId,
    required String reason,
    DateTime? from,
  });

  Future<void> archive(String id, String reason);

  Future<void> restore(String id);

  Future<List<LanguageOption>> languages();

  /// Branches the signed-in user may put a devotee in.
  Future<List<BranchOption>> myBranches();
}
