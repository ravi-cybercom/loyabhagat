/// One line of the activity log (ADM-09) or a devotee's history (DEV-12), as
/// the database returns it. The database has already hidden entries the user
/// may not see and taken out storage paths and, without
/// location.view_coordinates, map positions.
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.at,
    required this.action,
    this.actorId,
    this.actorName,
    this.tableName,
    this.recordId,
    this.devoteeId,
    this.devoteeName,
    this.devoteeCode,
    this.diff,
    this.context,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
    id: (j['id'] as num).toInt(),
    at: DateTime.parse(j['at'] as String).toLocal(),
    action: j['action'] as String,
    actorId: j['actor_id'] as String?,
    actorName: j['actor_name'] as String?,
    tableName: j['table_name'] as String?,
    recordId: j['record_id'] as String?,
    devoteeId: j['devotee_id'] as String?,
    devoteeName: j['devotee_name'] as String?,
    devoteeCode: j['devotee_code'] as String?,
    diff: j['diff'] as Map<String, dynamic>?,
    context: j['context'] as Map<String, dynamic>?,
  );

  final int id;
  final DateTime at;
  final String action;
  final String? actorId;
  final String? actorName;
  final String? tableName;
  final String? recordId;
  final String? devoteeId;
  final String? devoteeName;
  final String? devoteeCode;
  final Map<String, dynamic>? diff;
  final Map<String, dynamic>? context;

  /// The table without its schema, for example `devotee_address`.
  String? get table => tableName?.split('.').last;

  /// The fields this entry touched: old and new for a change, only the new
  /// value for an addition and only the old one for a removal. Empty values
  /// and ids are left out of additions and removals.
  List<FieldChange> get changes {
    final d = diff;
    if (d == null) return const [];
    if (action == 'insert' || action == 'delete') {
      final side = d[action == 'insert' ? 'new' : 'old'];
      if (side is! Map) return const [];
      return [
        for (final e in side.entries)
          if (!_hidden(e.key as String, e.value))
            FieldChange(
              e.key as String,
              action == 'delete' ? e.value : null,
              action == 'insert' ? e.value : null,
            ),
      ];
    }
    return [
      for (final e in d.entries)
        if (e.value is Map &&
            ((e.value as Map).containsKey('old') ||
                (e.value as Map).containsKey('new')))
          FieldChange(e.key, (e.value as Map)['old'], (e.value as Map)['new']),
    ];
  }

  static bool _hidden(String key, Object? value) =>
      value == null ||
      value == '' ||
      key == 'id' ||
      key.endsWith('_id') ||
      key == 'created_at' ||
      key == 'created_by';
}

/// One field of an [AuditEntry]: what it was and what it became.
class FieldChange {
  const FieldChange(this.field, this.before, this.after);

  final String field;
  final Object? before;
  final Object? after;
}

/// A page of entries, newest first. [nextBefore] asks for the next page.
class AuditPage {
  const AuditPage(this.entries, this.nextBefore);

  factory AuditPage.fromJson(Map<String, dynamic> j) => AuditPage([
    for (final e in j['entries'] as List? ?? const [])
      AuditEntry.fromJson(e as Map<String, dynamic>),
  ], (j['next_before'] as num?)?.toInt());

  final List<AuditEntry> entries;
  final int? nextBefore;
}

/// Filters for the activity log. Dates are whole days, both included.
class AuditFilters {
  const AuditFilters({
    this.actorId,
    this.actorName,
    this.action,
    this.tableName,
    this.recordId,
    this.from,
    this.to,
  });

  final String? actorId;

  /// Shown on the filter chip; not sent.
  final String? actorName;
  final String? action;
  final String? tableName;
  final String? recordId;
  final DateTime? from;
  final DateTime? to;

  int get count => [
    actorId,
    action,
    tableName,
    recordId,
    if (from != null || to != null) 'dates',
  ].where((v) => v != null && v.isNotEmpty).length;

  Map<String, dynamic> toJson() => {
    if (actorId != null) 'actor_id': actorId,
    if (action != null) 'action': action,
    if (tableName != null) 'table_name': tableName,
    if (recordId != null && recordId!.trim().isNotEmpty)
      'record_id': recordId!.trim(),
    if (from != null) 'from': _day(from!),
    if (to != null) 'to': _day(to!),
  };

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is AuditFilters &&
      other.actorId == actorId &&
      other.action == action &&
      other.tableName == tableName &&
      other.recordId == recordId &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode =>
      Object.hash(actorId, action, tableName, recordId, from, to);
}

/// The actions the log records, for the filter.
const auditActions = [
  'insert',
  'update',
  'delete',
  'login',
  'logout',
  'invite',
  'mfa_reset',
  'setting_changed',
  'consent_published',
  'import_started',
  'import_committing',
  'imported',
  'import_finished',
  'import_cancelled',
  'bootstrap_admin',
];

/// The tables whose changes are logged, for the filter.
const auditTables = [
  'core.admin_note',
  'core.app_user',
  'core.branch',
  'core.branch_coverage',
  'core.category',
  'core.change_request',
  'core.devotee',
  'core.devotee_address',
  'core.devotee_admin_profile',
  'core.devotee_association_status_history',
  'core.devotee_branch_assignment',
  'core.devotee_category_assignment',
  'core.devotee_contact',
  'core.devotee_language',
  'core.devotee_life_status_history',
  'core.devotee_photo',
  'core.devotee_relationship',
  'core.devotee_sant',
  'core.devotee_seva',
  'core.devotee_vehicle',
  'core.family',
  'core.family_membership',
  'core.geo_unit',
  'core.relationship_type',
  'core.role',
  'core.role_permission',
  'core.sansthan',
  'core.sant',
  'core.sant_branch',
  'core.seva_type',
  'core.user_geo_scope',
  'core.user_permission',
  'core.user_role',
];
