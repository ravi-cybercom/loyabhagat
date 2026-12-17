import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'lifecycle_models.dart';
import 'lifecycle_repository.dart';

class SupabaseLifecycleRepository implements LifecycleRepository {
  SupabaseLifecycleRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<LifeStatusInfo> lifeStatus(String devoteeId) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'devotee_life_status',
      params: {'p_devotee_id': devoteeId},
    );
    return LifeStatusInfo.fromJson(json);
  });

  // Goes through the admin-users Edge Function, which runs the database
  // function as the signed-in user and then blocks the login in Supabase Auth.
  @override
  Future<void> markDeceased(String devoteeId, DeathDraft death) => _guard(
    () => _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'mark_deceased',
        'devotee_id': devoteeId,
        'date_of_death': isoDate(death.dateOfDeath),
        'is_approximate': death.isApproximate,
        'location': ?death.location,
        'notes': ?death.notes,
      },
    ),
  );

  @override
  Future<void> restoreAlive(String devoteeId, {required String reason}) =>
      _guard(
        () => _client.rpc<void>(
          'devotee_restore_alive',
          params: {'p_devotee_id': devoteeId, 'p_reason': reason},
        ),
      );

  @override
  Future<AdminSection> adminSection(String devoteeId) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'devotee_admin_section',
      params: {'p_devotee_id': devoteeId},
    );
    return AdminSection.fromJson(json);
  });

  @override
  Future<void> setAssociationStatus(
    String devoteeId,
    AssociationStatus status, {
    required String reason,
    String? adminNotes,
  }) => _guard(
    () => _client.rpc<void>(
      'devotee_set_association_status',
      params: {
        'p_devotee_id': devoteeId,
        'p_status': status.code,
        'p_reason': reason,
        'p_admin_notes': adminNotes,
      },
    ),
  );

  @override
  Future<void> addNote(
    String devoteeId, {
    required NoteType type,
    required String note,
    required NoteVisibility visibility,
  }) => _guard(
    () => _client.rpc<String>(
      'admin_note_add',
      params: {
        'p_devotee_id': devoteeId,
        'p_note_type': type.name,
        'p_note': note,
        'p_visibility': visibility.code,
      },
    ),
  );

  @override
  Future<void> removeNote(String noteId, {required String reason}) => _guard(
    () => _client.rpc<void>(
      'admin_note_remove',
      params: {'p_note_id': noteId, 'p_reason': reason},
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
