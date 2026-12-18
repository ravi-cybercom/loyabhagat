import 'package:loya_bhagat/core/audit/audit_models.dart';
import 'package:loya_bhagat/core/audit/audit_repository.dart';
import 'package:loya_bhagat/core/map/map_point.dart';
import 'package:loya_bhagat/core/settings/settings_models.dart';
import 'package:loya_bhagat/core/settings/settings_repository.dart';

/// An entry for the tests; [id] also orders them, newest first.
AuditEntry entry(
  int id, {
  String action = 'update',
  String? table = 'core.devotee',
  String? actorId = 'u-admin',
  String? actorName = 'Asha Admin',
  String? devoteeId = 'd1',
  String? devoteeName = 'Ravi Patel',
  Map<String, dynamic>? diff,
}) => AuditEntry(
  id: id,
  at: DateTime(2026, 12, 18, 10).add(Duration(minutes: id)),
  action: action,
  tableName: table,
  recordId: 'r$id',
  actorId: actorId,
  actorName: actorName,
  devoteeId: devoteeId,
  devoteeName: devoteeName,
  devoteeCode: devoteeName == null ? null : 'LB-000$id',
  diff:
      diff ??
      {
        'occupation': {'old': 'Farmer', 'new': 'Teacher'},
      },
);

/// Serves [entries] newest first in pages of [pageSize], applying the actor,
/// action, table and devotee filters the way the database does.
class FakeAuditRepository implements AuditRepository {
  FakeAuditRepository({List<AuditEntry>? entries, this.pageSize = 50})
    : entries = entries ?? [];

  final List<AuditEntry> entries;
  final int pageSize;
  final listCalls = <AuditFilters>[];
  final historyCalls = <String>[];
  Object? error;

  @override
  Future<AuditPage> list(AuditFilters filters, {int? beforeId}) async {
    listCalls.add(filters);
    if (error != null) throw error!;
    return _page(
      entries.where(
        (e) =>
            (filters.actorId == null || e.actorId == filters.actorId) &&
            (filters.action == null || e.action == filters.action) &&
            (filters.tableName == null || e.tableName == filters.tableName),
      ),
      beforeId,
    );
  }

  @override
  Future<AuditPage> devoteeHistory(String devoteeId, {int? beforeId}) async {
    historyCalls.add(devoteeId);
    if (error != null) throw error!;
    return _page(entries.where((e) => e.devoteeId == devoteeId), beforeId);
  }

  AuditPage _page(Iterable<AuditEntry> hits, int? beforeId) {
    final sorted =
        hits.where((e) => beforeId == null || e.id < beforeId).toList()
          ..sort((a, b) => b.id.compareTo(a.id));
    final page = sorted.take(pageSize).toList();
    return AuditPage(page, sorted.length > pageSize ? page.last.id : null);
  }
}

const sampleConsent =
    'I agree that the sansthan keeps these details to '
    'look after devotees and to contact me.';

class FakeSettingsRepository implements SettingsRepository {
  FakeSettingsRepository({
    this.registrationOpen = true,
    this.mapStart = defaultMapStart,
    List<ConsentText>? consents,
  }) : consents =
           consents ??
           [
             ConsentText(
               version: '2026-12-v1',
               bodyEn: sampleConsent,
               bodyGu: 'હું સંમત છું કે સંસ્થાન આ વિગતો રાખે.',
               publishedAt: DateTime(2026, 12, 18),
               publishedBy: 'Asha Admin',
               agreed: 3,
             ),
           ];

  bool registrationOpen;
  MapView mapStart;
  final List<ConsentText> consents;
  final published = <String>[];

  @override
  Future<AppSettings> settings() async => AppSettings(
    registrationOpen: registrationOpen,
    mapStart: mapStart,
    consent: consents.firstOrNull,
  );

  @override
  Future<void> setRegistrationOpen(bool open) async => registrationOpen = open;

  @override
  Future<void> setMapStart(MapView view) async => mapStart = view;

  @override
  Future<List<ConsentText>> consentTexts() async => List.of(consents);

  @override
  Future<void> publishConsent({
    required String version,
    required String bodyEn,
    required String bodyGu,
  }) async {
    published.add(version);
    consents.insert(
      0,
      ConsentText(
        version: version,
        bodyEn: bodyEn,
        bodyGu: bodyGu,
        publishedAt: DateTime(2026, 12, 19),
        publishedBy: 'Asha Admin',
        agreed: 0,
      ),
    );
  }
}
