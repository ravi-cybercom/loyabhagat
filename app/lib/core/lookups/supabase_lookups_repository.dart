import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import '../photo/photo_models.dart';
import 'lookups_models.dart';
import 'lookups_repository.dart';

class SupabaseLookupsRepository implements LookupsRepository {
  SupabaseLookupsRepository(this._client);

  final SupabaseClient _client;

  StorageFileApi get _santBucket => _client.storage.from(santPhotoBucket);

  Future<List<T>> _rows<T>(
    String fn,
    Map<String, dynamic> params,
    T Function(Map<String, dynamic>) parse,
  ) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(fn, params: params);
    return [for (final r in rows) parse(r as Map<String, dynamic>)];
  });

  Future<void> _call(String fn, Map<String, dynamic> params) =>
      _guard(() => _client.rpc<dynamic>(fn, params: params));

  // Categories.
  @override
  Future<List<Category>> categories({bool includeInactive = false}) => _rows(
    'category_list',
    {'p_include_inactive': includeInactive},
    Category.fromJson,
  );

  @override
  Future<void> createCategory({required String name, String? nameGu}) =>
      _call('admin_category_create', {'p_name': name, 'p_name_gu': nameGu});

  @override
  Future<void> updateCategory(
    String id, {
    required String name,
    String? nameGu,
    required bool isActive,
  }) => _call('admin_category_update', {
    'p_id': id,
    'p_name': name,
    'p_name_gu': nameGu,
    'p_is_active': isActive,
  });

  @override
  Future<void> reorderCategories(List<String> ids) =>
      _call('admin_category_reorder', {'p_ids': ids});

  @override
  Future<CategoryInfo?> devoteeCategory(String devoteeId) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>?>(
      'devotee_category',
      params: {'p_devotee_id': devoteeId},
    );
    return json == null ? null : CategoryInfo.fromJson(json);
  });

  @override
  Future<void> setDevoteeCategory(
    String devoteeId,
    String? categoryId, {
    required String reason,
  }) => _call('devotee_set_category', {
    'p_devotee_id': devoteeId,
    'p_category_id': categoryId,
    'p_reason': reason,
  });

  // Sants.
  @override
  Future<List<Sant>> sants({bool includeInactive = false}) => _rows(
    'sant_list',
    {'p_include_inactive': includeInactive},
    Sant.fromJson,
  );

  @override
  Future<List<SantBranch>> santBranchHistory(String santId) => _rows(
    'sant_branch_history',
    {'p_sant_id': santId},
    (j) => SantBranch.fromJson({...j, 'name_gu': null}),
  );

  @override
  Future<String> createSant({
    String? title,
    required String name,
    String? nameGu,
    String? notes,
  }) => _guard(
    () => _client.rpc<String>(
      'admin_sant_create',
      params: {
        'p_title': title,
        'p_name': name,
        'p_name_gu': nameGu,
        'p_notes': notes,
      },
    ),
  );

  @override
  Future<void> updateSant(
    String id, {
    String? title,
    required String name,
    String? nameGu,
    String? notes,
    required bool isActive,
  }) => _call('admin_sant_update', {
    'p_id': id,
    'p_title': title,
    'p_name': name,
    'p_name_gu': nameGu,
    'p_notes': notes,
    'p_is_active': isActive,
  });

  @override
  Future<void> addSantBranch(String santId, String branchId) => _call(
    'admin_sant_add_branch',
    {'p_sant_id': santId, 'p_branch_id': branchId},
  );

  @override
  Future<void> endSantBranch(String santBranchId) =>
      _call('admin_sant_end_branch', {'p_sant_branch_id': santBranchId});

  @override
  Future<Uint8List> santPhoto(String path) =>
      _guard(() => _santBucket.download(path));

  @override
  Future<void> uploadSantPhoto(String santId, PreparedPhoto photo) =>
      _guard(() async {
        final id = newPhotoId();
        const options = FileOptions(contentType: 'image/jpeg', upsert: false);
        await _santBucket.uploadBinary(
          thumbPath(santId, id),
          photo.thumb,
          fileOptions: options,
        );
        await _santBucket.uploadBinary(
          photoPath(santId, id),
          photo.full,
          fileOptions: options,
        );
        await _client.rpc<void>(
          'admin_sant_photo_register',
          params: {'p_sant_id': santId, 'p_photo_id': id},
        );
      });

  @override
  Future<void> removeSantPhoto(String santId) =>
      _call('admin_sant_photo_remove', {'p_sant_id': santId});

  // Seva types.
  @override
  Future<List<SevaType>> sevaTypes({bool includeInactive = false}) => _rows(
    'seva_type_list',
    {'p_include_inactive': includeInactive},
    SevaType.fromJson,
  );

  @override
  Future<void> createSevaType({required String name, String? nameGu}) =>
      _call('admin_seva_type_create', {'p_name': name, 'p_name_gu': nameGu});

  @override
  Future<void> updateSevaType(
    String id, {
    required String name,
    String? nameGu,
    required bool isActive,
  }) => _call('admin_seva_type_update', {
    'p_id': id,
    'p_name': name,
    'p_name_gu': nameGu,
    'p_is_active': isActive,
  });

  // A devotee's Sants and seva.
  @override
  Future<SantSevaInfo> devoteeSantSeva(String devoteeId) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'devotee_sant_seva',
      params: {'p_devotee_id': devoteeId},
    );
    return SantSevaInfo.fromJson(json);
  });

  @override
  Future<void> addDevoteeSant(String devoteeId, String santId) => _call(
    'devotee_add_sant',
    {'p_devotee_id': devoteeId, 'p_sant_id': santId},
  );

  @override
  Future<void> endDevoteeSant(String linkId, {required String reason}) =>
      _call('devotee_end_sant', {'p_link_id': linkId, 'p_reason': reason});

  @override
  Future<void> addDevoteeSeva(
    String devoteeId,
    String sevaTypeId, {
    SevaLevel? level,
  }) => _call('devotee_add_seva', {
    'p_devotee_id': devoteeId,
    'p_seva_type_id': sevaTypeId,
    'p_level': level?.code,
  });

  @override
  Future<void> setDevoteeSevaLevel(String linkId, SevaLevel? level) => _call(
    'devotee_set_seva_level',
    {'p_link_id': linkId, 'p_level': level?.code},
  );

  @override
  Future<void> endDevoteeSeva(String linkId, {required String reason}) =>
      _call('devotee_end_seva', {'p_link_id': linkId, 'p_reason': reason});

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    } on StorageException catch (e) {
      throw AppException(e.message, code: e.statusCode);
    }
  }
}
