import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import '../map/map_point.dart';
import 'address_models.dart';
import 'address_repository.dart';

String? _iso(DateTime? d) => d?.toIso8601String().substring(0, 10);

class SupabaseAddressRepository implements AddressRepository {
  SupabaseAddressRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AddressBook> addresses(
    String devoteeId, {
    bool includeHistory = false,
  }) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'devotee_addresses',
      params: {'p_devotee_id': devoteeId, 'p_include_history': includeHistory},
    );
    return AddressBook.fromJson(json);
  });

  @override
  Future<String> add(String devoteeId, AddressDraft draft) => _guard(
    () => _client.rpc<String>(
      'devotee_address_add',
      params: {'p_devotee_id': devoteeId, 'p': draft.toJson()},
    ),
  );

  @override
  Future<String> change(
    String addressId,
    AddressDraft draft, {
    required String reason,
    DateTime? from,
  }) => _guard(
    () => _client.rpc<String>(
      'devotee_address_change',
      params: {
        'p_address_id': addressId,
        'p': draft.toJson()..remove('valid_from'),
        'p_reason': reason,
        'p_from': ?_iso(from),
      },
    ),
  );

  @override
  Future<void> correct(String addressId, AddressDraft draft) => _guard(
    () => _client.rpc<void>(
      'devotee_address_correct',
      params: {
        'p_address_id': addressId,
        'p': draft.toJson()
          ..remove('address_type')
          ..remove('valid_from'),
      },
    ),
  );

  @override
  Future<void> end(String addressId, {required String reason, DateTime? on}) =>
      _guard(
        () => _client.rpc<void>(
          'devotee_address_end',
          params: {
            'p_address_id': addressId,
            'p_reason': reason,
            'p_on': ?_iso(on),
          },
        ),
      );

  @override
  Future<void> verify(String addressId, VerificationStatus status) => _guard(
    () => _client.rpc<void>(
      'devotee_address_verify',
      params: {'p_address_id': addressId, 'p_status': status.code},
    ),
  );

  @override
  Future<MapView?> centreFor(String geoUnitId) => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'geo_centre',
      params: {'p_geo_unit_id': geoUnitId},
    );
    if (rows.isEmpty) return null;
    final r = rows.first as Map;
    return MapView(
      MapPoint(
        (r['latitude'] as num).toDouble(),
        (r['longitude'] as num).toDouble(),
      ),
      (r['zoom'] as num).toDouble(),
    );
  });

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
