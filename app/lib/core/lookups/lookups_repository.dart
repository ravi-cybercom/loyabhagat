import 'dart:typed_data';

import '../photo/photo_models.dart' show PreparedPhoto;
import 'lookups_models.dart';

/// Categories, Sants, seva types and a devotee's links to them. The database
/// decides who may see or change each; this class only asks.
abstract interface class LookupsRepository {
  // Categories (admin-only data).
  Future<List<Category>> categories({bool includeInactive = false});
  Future<void> createCategory({required String name, String? nameGu});
  Future<void> updateCategory(
    String id, {
    required String name,
    String? nameGu,
    required bool isActive,
  });

  /// Puts every category in the order given.
  Future<void> reorderCategories(List<String> ids);

  /// Null when the user may not see this devotee's category.
  Future<CategoryInfo?> devoteeCategory(String devoteeId);

  /// Gives, changes or (with a null [categoryId]) takes off the category.
  Future<void> setDevoteeCategory(
    String devoteeId,
    String? categoryId, {
    required String reason,
  });

  // Sants.
  Future<List<Sant>> sants({bool includeInactive = false});
  Future<List<SantBranch>> santBranchHistory(String santId);
  Future<String> createSant({
    String? title,
    required String name,
    String? nameGu,
    String? notes,
  });
  Future<void> updateSant(
    String id, {
    String? title,
    required String name,
    String? nameGu,
    String? notes,
    required bool isActive,
  });
  Future<void> addSantBranch(String santId, String branchId);
  Future<void> endSantBranch(String santBranchId);
  Future<Uint8List> santPhoto(String path);
  Future<void> uploadSantPhoto(String santId, PreparedPhoto photo);
  Future<void> removeSantPhoto(String santId);

  // Seva types.
  Future<List<SevaType>> sevaTypes({bool includeInactive = false});
  Future<void> createSevaType({required String name, String? nameGu});
  Future<void> updateSevaType(
    String id, {
    required String name,
    String? nameGu,
    required bool isActive,
  });

  // A devotee's Sants and seva.
  Future<SantSevaInfo> devoteeSantSeva(String devoteeId);
  Future<void> addDevoteeSant(String devoteeId, String santId);
  Future<void> endDevoteeSant(String linkId, {required String reason});
  Future<void> addDevoteeSeva(
    String devoteeId,
    String sevaTypeId, {
    SevaLevel? level,
  });
  Future<void> setDevoteeSevaLevel(String linkId, SevaLevel? level);
  Future<void> endDevoteeSeva(String linkId, {required String reason});
}
