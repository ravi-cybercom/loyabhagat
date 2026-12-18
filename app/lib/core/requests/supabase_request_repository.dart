import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'request_models.dart';
import 'request_repository.dart';

/// The first consent text version (AUTH-05). The form uses the version in
/// App settings (ADM-10); this is only the fallback before any is published.
/// The database refuses a registration that names an older version.
const consentVersion = '2026-12-v1';

class SupabaseRequestRepository implements RequestRepository {
  SupabaseRequestRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) async {
    try {
      return await _client.rpc<T>(fn, params: params);
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }

  List<Map<String, dynamic>> _rows(Object? rows) => [
    for (final r in rows as List? ?? const []) r as Map<String, dynamic>,
  ];

  @override
  Future<SentRequest?> myRegistration() async {
    final j = await _rpc<dynamic>('my_registration');
    return j == null ? null : SentRequest.fromJson(j as Map<String, dynamic>);
  }

  @override
  Future<List<BranchChoice>> registrationBranches() async => [
    for (final r in _rows(await _rpc<dynamic>('registration_branches')))
      BranchChoice.fromJson(r),
  ];

  @override
  Future<String> submitRegistration(RegistrationInput input) =>
      _rpc<String>('registration_submit', {
        'p': input.toJson(),
        'p_geo_unit_id': input.geoUnitId,
        'p_branch_id': input.branchId,
        'p_consent_version': input.consentVersion,
      });

  @override
  Future<void> withdrawRegistration() => _rpc<dynamic>('registration_withdraw');

  @override
  Future<List<RegistrationRow>> registrations({
    RequestStatus status = RequestStatus.pending,
  }) async => [
    for (final r in _rows(
      await _rpc<dynamic>('registration_list', {
        'p_status': status.code,
        'p_limit': 200,
      }),
    ))
      RegistrationRow.fromJson(r),
  ];

  @override
  Future<RegistrationDetail> registration(String id) async =>
      RegistrationDetail.fromJson(
        await _rpc<Map<String, dynamic>>('registration_get', {'p_id': id}),
      );

  @override
  Future<void> approveRegistration(String id, RegistrationApproval approval) =>
      _rpc<dynamic>('registration_review', {
        'p_id': id,
        'p_action': 'approve',
        'p': approval.toJson(),
      });

  @override
  Future<void> returnRegistration(
    String id, {
    required String action,
    required String note,
  }) => _rpc<dynamic>('registration_review', {
    'p_id': id,
    'p_action': action,
    'p': {'note': note},
  });

  @override
  Future<ReviewCounts> reviewCounts() async =>
      ReviewCounts.fromJson(await _rpc<Map<String, dynamic>>('review_counts'));

  @override
  Future<MyProfile> myProfile() async =>
      MyProfile.fromJson(await _rpc<Map<String, dynamic>>('my_profile'));

  @override
  Future<MyFamily> myFamily() async =>
      MyFamily.fromJson(await _rpc<Map<String, dynamic>>('my_family'));

  @override
  Future<List<SentRequest>> myRequests() async => [
    for (final r in _rows(await _rpc<dynamic>('my_requests')))
      SentRequest.fromJson(r),
  ];

  @override
  Future<String> submitChange(RequestType type, Map<String, dynamic> changes) =>
      _rpc<String>('change_request_submit', {
        'p_type': type.code,
        'p': changes,
      });

  @override
  Future<void> resubmitChange(String id, Map<String, dynamic> changes) =>
      _rpc<dynamic>('change_request_resubmit', {'p_id': id, 'p': changes});

  @override
  Future<void> withdrawChange(String id) =>
      _rpc<dynamic>('change_request_withdraw', {'p_id': id});

  @override
  Future<List<ChangeRequestRow>> changeRequests({
    RequestStatus status = RequestStatus.pending,
    RequestType? type,
  }) async => [
    for (final r in _rows(
      await _rpc<dynamic>('change_request_list', {
        'p_status': status.code,
        'p_type': type?.code,
        'p_limit': 200,
      }),
    ))
      ChangeRequestRow.fromJson(r),
  ];

  @override
  Future<ChangeRequestDetail> changeRequest(String id) async =>
      ChangeRequestDetail.fromJson(
        await _rpc<Map<String, dynamic>>('change_request_get', {'p_id': id}),
      );

  @override
  Future<void> approveChange(String id, {String? relativeId, String? note}) =>
      _rpc<dynamic>('change_request_review', {
        'p_id': id,
        'p_action': 'approve',
        'p': {
          'relative_id': ?relativeId,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
      });

  @override
  Future<void> returnChange(
    String id, {
    required String action,
    required String note,
  }) => _rpc<dynamic>('change_request_review', {
    'p_id': id,
    'p_action': action,
    'p': {'note': note},
  });
}
