import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'audit_models.dart';
import 'audit_repository.dart';

class SupabaseAuditRepository implements AuditRepository {
  SupabaseAuditRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AuditPage> list(AuditFilters filters, {int? beforeId}) =>
      _page('audit_list', {
        'p': {...filters.toJson(), 'before_id': ?beforeId},
      });

  @override
  Future<AuditPage> devoteeHistory(String devoteeId, {int? beforeId}) => _page(
    'devotee_history',
    {'p_devotee_id': devoteeId, 'p_before_id': beforeId},
  );

  Future<AuditPage> _page(String fn, Map<String, dynamic> params) async {
    try {
      return AuditPage.fromJson(
        await _client.rpc<Map<String, dynamic>>(fn, params: params),
      );
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
