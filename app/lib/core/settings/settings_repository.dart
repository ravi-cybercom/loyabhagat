import '../map/map_point.dart';
import 'settings_models.dart';

/// App settings and consent texts (ADM-10). Anyone signed in reads the
/// settings; changing them needs settings.manage, checked by the database.
abstract interface class SettingsRepository {
  Future<AppSettings> settings();

  Future<void> setRegistrationOpen(bool open);

  Future<void> setMapStart(MapView view);

  Future<List<ConsentText>> consentTexts();

  Future<void> publishConsent({
    required String version,
    required String bodyEn,
    required String bodyGu,
  });
}
