import 'devotee_models.dart';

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
