import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'devotee_models.dart';
import 'devotee_repository.dart';

class SupabaseDevoteeRepository implements DevoteeRepository {
  SupabaseDevoteeRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<DevoteePage> search({
    String query = '',
    String? branchId,
    bool includeDeceased = false,
    bool includeArchived = false,
    int limit = 50,
    int offset = 0,
  }) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'devotee_search',
      params: {
        'p_query': query,
        'p_branch_id': branchId,
        'p_include_deceased': includeDeceased,
        'p_include_archived': includeArchived,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    final items = [
      for (final r in rows)
        DevoteeSummary.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
    final total = rows.isEmpty
        ? 0
        : ((rows.first as Map)['total_count'] as num).toInt();
    return DevoteePage(items, total);
  });

  @override
  Future<DevoteeDetail> get(String id) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'devotee_get',
      params: {'p_id': id},
    );
    return DevoteeDetail.fromJson(json);
  });

  @override
  Future<String> create(DevoteeDraft draft) => _guard(
    () => _client.rpc<String>('devotee_create', params: {'p': draft.toJson()}),
  );

  @override
  Future<void> update(String id, DevoteeDraft draft) => _guard(
    () => _client.rpc<void>(
      'devotee_update',
      params: {'p_id': id, 'p': draft.toJson()..remove('branch_id')},
    ),
  );

  @override
  Future<void> changeBranch(
    String id, {
    required String branchId,
    required String reason,
    DateTime? from,
  }) => _guard(
    () => _client.rpc<void>(
      'devotee_change_branch',
      params: {
        'p_id': id,
        'p_branch_id': branchId,
        'p_reason': reason,
        'p_valid_from': from?.toIso8601String().substring(0, 10),
      },
    ),
  );

  @override
  Future<void> archive(String id, String reason) => _guard(
    () => _client.rpc<void>(
      'devotee_archive',
      params: {'p_id': id, 'p_reason': reason},
    ),
  );

  @override
  Future<void> restore(String id) =>
      _guard(() => _client.rpc<void>('devotee_restore', params: {'p_id': id}));

  @override
  Future<List<LanguageOption>> languages() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('language_list');
    return [
      for (final r in rows)
        LanguageOption.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  });

  @override
  Future<List<BranchOption>> myBranches() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('my_branches');
    return [
      for (final r in rows)
        BranchOption.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  });

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
