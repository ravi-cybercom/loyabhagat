import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'deletion_models.dart';
import 'deletion_repository.dart';

class SupabaseDeletionRepository implements DeletionRepository {
  SupabaseDeletionRepository(this._client);

  final SupabaseClient _client;
  static const _function = 'admin-users';

  @override
  Future<MyDeletionRequest?> myRequest() => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>?>(
      'my_account_deletion',
    );
    return json == null ? null : MyDeletionRequest.fromJson(json);
  });

  @override
  Future<void> request({String? reason}) => _guard(
    () => _client.rpc<void>(
      'account_deletion_request',
      params: {'p_reason': reason},
    ),
  );

  @override
  Future<void> withdraw() =>
      _guard(() => _client.rpc<void>('account_deletion_withdraw'));

  @override
  Future<List<DeletionRequest>> list({bool done = false}) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'account_deletion_list',
      params: {'p_status': done ? 'done' : 'pending'},
    );
    return [
      for (final r in rows) DeletionRequest.fromJson(r as Map<String, dynamic>),
    ];
  });

  @override
  Future<int> pendingCount() =>
      _guard(() => _client.rpc<int>('account_deletion_count'));

  @override
  Future<void> review(
    String requestId,
    DeletionDecision decision, {
    String? note,
  }) => _guard(
    () => _client.functions.invoke(
      _function,
      body: {
        'action': 'review_deletion',
        'request_id': requestId,
        'decision': decision.wire,
        'note': ?note,
      },
    ),
  );

  @override
  Future<void> eraseDevotee(String devoteeId, {required String reason}) =>
      _guard(
        () => _client.functions.invoke(
          _function,
          body: {
            'action': 'erase_devotee',
            'devotee_id': devoteeId,
            'reason': reason,
          },
        ),
      );

  @override
  Future<void> finish(String requestId) => _guard(
    () => _client.functions.invoke(
      _function,
      body: {'action': 'finish_deletion', 'request_id': requestId},
    ),
  );

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map && details['error'] is String
          ? details['error'] as String
          : 'request failed (${e.status})';
      throw AppException(message, code: '${e.status}');
    }
  }
}
