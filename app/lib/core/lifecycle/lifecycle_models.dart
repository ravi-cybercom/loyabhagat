/// Life status, association status and admin notes as returned by the M7
/// database functions (supabase/migrations/20261217160000_m7_lifecycle.sql).
library;

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

String isoDate(DateTime d) => d.toIso8601String().substring(0, 10);

List<Map<String, dynamic>> _rows(Object? v) => [
  for (final r in (v as List?) ?? const []) Map<String, dynamic>.from(r as Map),
];

/// The death details recorded when the devotee was marked deceased.
class DeathInfo {
  const DeathInfo({
    required this.dateOfDeath,
    this.isApproximate = false,
    this.location,
    this.notes,
    this.recordedAt,
    this.recordedBy,
  });

  factory DeathInfo.fromJson(Map<String, dynamic> j) => DeathInfo(
    dateOfDeath: _date(j['date_of_death'])!,
    isApproximate: j['is_approximate'] as bool? ?? false,
    location: j['location'] as String?,
    notes: j['notes'] as String?,
    recordedAt: _date(j['recorded_at']),
    recordedBy: j['recorded_by'] as String?,
  );

  final DateTime dateOfDeath;
  final bool isApproximate;
  final String? location;
  final String? notes;
  final DateTime? recordedAt;
  final String? recordedBy;
}

/// One change of life status: marked deceased, or put back to alive.
class LifeStatusChange {
  const LifeStatusChange({
    required this.status,
    required this.changedAt,
    this.dateOfDeath,
    this.isApproximate = false,
    this.location,
    this.reason,
    this.changedBy,
  });

  factory LifeStatusChange.fromJson(Map<String, dynamic> j) => LifeStatusChange(
    status: j['status'] as String,
    changedAt: _date(j['changed_at'])!,
    dateOfDeath: _date(j['date_of_death']),
    isApproximate: j['is_approximate'] as bool? ?? false,
    location: j['location'] as String?,
    reason: j['reason'] as String?,
    changedBy: j['changed_by'] as String?,
  );

  final String status;
  final DateTime changedAt;
  final DateTime? dateOfDeath;
  final bool isApproximate;
  final String? location;
  final String? reason;
  final String? changedBy;

  bool get isDeceased => status == 'deceased';
}

class LifeStatusInfo {
  const LifeStatusInfo({
    this.lifeStatus = 'alive',
    this.death,
    this.history = const [],
    this.canMarkDeceased = false,
    this.canRestore = false,
  });

  factory LifeStatusInfo.fromJson(Map<String, dynamic> j) => LifeStatusInfo(
    lifeStatus: j['life_status'] as String? ?? 'alive',
    death: j['death'] == null
        ? null
        : DeathInfo.fromJson(Map<String, dynamic>.from(j['death'] as Map)),
    history: [
      for (final r in _rows(j['history'])) LifeStatusChange.fromJson(r),
    ],
    canMarkDeceased: j['can_mark_deceased'] as bool? ?? false,
    canRestore: j['can_restore'] as bool? ?? false,
  );

  final String lifeStatus;
  final DeathInfo? death;
  final List<LifeStatusChange> history;
  final bool canMarkDeceased;
  final bool canRestore;

  bool get isDeceased => lifeStatus == 'deceased';
}

/// What the user enters when marking a devotee deceased.
class DeathDraft {
  const DeathDraft({
    required this.dateOfDeath,
    this.isApproximate = false,
    this.location,
    this.notes,
  });

  final DateTime dateOfDeath;
  final bool isApproximate;
  final String? location;
  final String? notes;
}

/// The admin-only association status (never shown to the devotee).
enum AssociationStatus {
  active('active'),
  inactive('inactive'),
  temporarilyAway('temporarily_away'),
  underReview('under_review');

  const AssociationStatus(this.code);

  final String code;

  static AssociationStatus fromCode(String c) =>
      values.firstWhere((s) => s.code == c, orElse: () => underReview);
}

class AssociationChange {
  const AssociationChange({
    required this.newStatus,
    required this.reason,
    required this.changedAt,
    this.previousStatus,
    this.adminNotes,
    this.changedBy,
  });

  factory AssociationChange.fromJson(Map<String, dynamic> j) =>
      AssociationChange(
        previousStatus: j['previous_status'] == null
            ? null
            : AssociationStatus.fromCode(j['previous_status'] as String),
        newStatus: AssociationStatus.fromCode(j['new_status'] as String),
        reason: j['reason'] as String? ?? '',
        adminNotes: j['admin_notes'] as String?,
        changedAt: _date(j['changed_at'])!,
        changedBy: j['changed_by'] as String?,
      );

  final AssociationStatus? previousStatus;
  final AssociationStatus newStatus;
  final String reason;
  final String? adminNotes;
  final DateTime changedAt;
  final String? changedBy;
}

class AssociationInfo {
  const AssociationInfo({
    required this.status,
    this.since,
    this.history = const [],
  });

  factory AssociationInfo.fromJson(Map<String, dynamic> j) => AssociationInfo(
    status: AssociationStatus.fromCode(j['status'] as String),
    since: _date(j['since']),
    history: [
      for (final r in _rows(j['history'])) AssociationChange.fromJson(r),
    ],
  );

  final AssociationStatus status;
  final DateTime? since;
  final List<AssociationChange> history;
}

enum NoteType { general, status, family, verification }

enum NoteVisibility {
  adminOnly('admin_only'),
  adminAndEditor('admin_and_editor');

  const NoteVisibility(this.code);

  final String code;

  static NoteVisibility fromCode(String c) =>
      values.firstWhere((v) => v.code == c, orElse: () => adminOnly);
}

class AdminNote {
  const AdminNote({
    required this.id,
    required this.type,
    required this.note,
    required this.visibility,
    required this.createdAt,
    this.createdBy,
    this.canRemove = false,
  });

  factory AdminNote.fromJson(Map<String, dynamic> j) => AdminNote(
    id: j['id'] as String,
    type: NoteType.values.firstWhere(
      (t) => t.name == j['note_type'],
      orElse: () => NoteType.general,
    ),
    note: j['note'] as String,
    visibility: NoteVisibility.fromCode(j['visibility'] as String),
    createdAt: _date(j['created_at'])!,
    createdBy: j['created_by'] as String?,
    canRemove: j['can_remove'] as bool? ?? false,
  );

  final String id;
  final NoteType type;
  final String note;
  final NoteVisibility visibility;
  final DateTime createdAt;
  final String? createdBy;
  final bool canRemove;
}

/// The profile's Admin section. A part is null when the user may not see it.
class AdminSection {
  const AdminSection({
    this.association,
    this.canSetAssociation = false,
    this.notes,
    this.canWriteNote = false,
    this.canWriteAdminOnly = false,
  });

  factory AdminSection.fromJson(Map<String, dynamic> j) => AdminSection(
    association: j['association'] == null
        ? null
        : AssociationInfo.fromJson(
            Map<String, dynamic>.from(j['association'] as Map),
          ),
    canSetAssociation: j['can_set_association'] as bool? ?? false,
    notes: j['notes'] == null
        ? null
        : [for (final r in _rows(j['notes'])) AdminNote.fromJson(r)],
    canWriteNote: j['can_write_note'] as bool? ?? false,
    canWriteAdminOnly: j['can_write_admin_only'] as bool? ?? false,
  );

  final AssociationInfo? association;
  final bool canSetAssociation;
  final List<AdminNote>? notes;
  final bool canWriteNote;
  final bool canWriteAdminOnly;

  /// Nothing to show: the section is left off the profile.
  bool get isEmpty => association == null && notes == null;
}
