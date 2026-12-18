import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import '../map/map_point.dart';
import 'settings_models.dart';
import 'settings_repository.dart';

class SupabaseSettingsRepository implements SettingsRepository {
  SupabaseSettingsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AppSettings> settings() async =>
      AppSettings.fromJson(await _call<Map<String, dynamic>>('app_settings'));

  @override
  Future<void> setRegistrationOpen(bool open) =>
      _set('registration_open', open);

  @override
  Future<void> setMapStart(MapView view) => _set('map_start', {
    'lat': view.centre.latitude,
    'lng': view.centre.longitude,
    'zoom': view.zoom,
  });

  @override
  Future<List<ConsentText>> consentTexts() async => [
    for (final c in await _call<List<dynamic>>('consent_list'))
      ConsentText.fromJson(c as Map<String, dynamic>),
  ];

  @override
  Future<void> publishConsent({
    required String version,
    required String bodyEn,
    required String bodyGu,
  }) => _call<void>('consent_publish', {
    'p_version': version,
    'p_body_en': bodyEn,
    'p_body_gu': bodyGu,
  });

  Future<void> _set(String key, Object value) =>
      _call<void>('app_setting_set', {'p_key': key, 'p_value': value});

  Future<T> _call<T>(String fn, [Map<String, dynamic>? params]) async {
    try {
      return await _client.rpc<T>(fn, params: params);
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    }
  }
}
