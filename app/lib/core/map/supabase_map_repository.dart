import 'package:supabase_flutter/supabase_flutter.dart';

import '../devotee/devotee_search.dart';
import '../errors/app_exception.dart';
import 'map_models.dart';
import 'map_repository.dart';

class SupabaseMapRepository implements MapRepository {
  SupabaseMapRepository(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> _rpc(
    String fn,
    Map<String, dynamic> params,
  ) async {
    try {
      return await _client.rpc<Map<String, dynamic>>(fn, params: params);
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }

  @override
  Future<MapPointsResult> points(
    MapBounds bounds,
    DevoteeFilters filters,
  ) async => MapPointsResult.fromJson(
    await _rpc('map_points', {
      'p_west': bounds.west,
      'p_south': bounds.south,
      'p_east': bounds.east,
      'p_north': bounds.north,
      'p_filters': filters.toJson(forMap: true),
    }),
  );

  @override
  Future<MapCard> card(String addressId) async =>
      MapCard.fromJson(await _rpc('map_card', {'p_address_id': addressId}));
}
