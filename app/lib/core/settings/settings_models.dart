import '../map/map_point.dart';

/// Where the map opens when no setting is saved: Gujarat.
const defaultMapStart = MapView(MapPoint(22.6, 71.6), 6);

/// One published consent text (AUTH-05). Published texts never change; a new
/// wording is a new version.
class ConsentText {
  const ConsentText({
    required this.version,
    required this.bodyEn,
    required this.bodyGu,
    required this.publishedAt,
    this.publishedBy,
    this.agreed,
  });

  factory ConsentText.fromJson(Map<String, dynamic> j) => ConsentText(
    version: j['version'] as String,
    bodyEn: j['body_en'] as String,
    bodyGu: j['body_gu'] as String,
    publishedAt: DateTime.parse(j['published_at'] as String).toLocal(),
    publishedBy: j['published_by_name'] as String?,
    agreed: (j['agreed'] as num?)?.toInt(),
  );

  final String version;
  final String bodyEn;
  final String bodyGu;
  final DateTime publishedAt;

  /// Who published it (consent list only).
  final String? publishedBy;

  /// How many users agreed to this version (consent list only).
  final int? agreed;

  String body(String language) => language == 'gu' ? bodyGu : bodyEn;
}

/// Settings every signed-in user reads (ADM-10).
class AppSettings {
  const AppSettings({
    required this.registrationOpen,
    required this.mapStart,
    this.consent,
  });

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    final m = j['map_start'] as Map<String, dynamic>?;
    return AppSettings(
      registrationOpen: j['registration_open'] as bool? ?? true,
      mapStart: m == null
          ? defaultMapStart
          : MapView(
              MapPoint(
                (m['lat'] as num).toDouble(),
                (m['lng'] as num).toDouble(),
              ),
              (m['zoom'] as num).toDouble(),
            ),
      consent: j['consent'] == null
          ? null
          : ConsentText.fromJson(j['consent'] as Map<String, dynamic>),
    );
  }

  final bool registrationOpen;
  final MapView mapStart;

  /// The consent text in force; null only before any is published.
  final ConsentText? consent;
}
