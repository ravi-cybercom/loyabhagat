/// Imports as returned by the public.import_* functions
/// (supabase/migrations/20261218160000_m14_import.sql).
library;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// Where an import stands.
enum ImportStatus {
  mapping,
  validating,
  ready,
  importing,
  done,
  failed,
  cancelled;

  static ImportStatus fromCode(String? code) =>
      values.firstWhere((s) => s.name == code, orElse: () => failed);

  bool get isOpen =>
      this == mapping ||
      this == validating ||
      this == ready ||
      this == importing;
}

/// Row counts by state.
class ImportCounts {
  const ImportCounts({
    this.staged = 0,
    this.unchecked = 0,
    this.valid = 0,
    this.invalid = 0,
    this.duplicate = 0,
    this.toImport = 0,
    this.imported = 0,
    this.skipped = 0,
    this.failed = 0,
  });

  factory ImportCounts.fromJson(Map<String, dynamic>? j) => ImportCounts(
    staged: _int(j?['staged']),
    unchecked: _int(j?['unchecked']),
    valid: _int(j?['valid']),
    invalid: _int(j?['invalid']),
    duplicate: _int(j?['duplicate']),
    toImport: _int(j?['to_import']),
    imported: _int(j?['imported']),
    skipped: _int(j?['skipped']),
    failed: _int(j?['failed']),
  );

  final int staged;
  final int unchecked;
  final int valid;
  final int invalid;
  final int duplicate;
  final int toImport;
  final int imported;
  final int skipped;
  final int failed;

  /// Rows not saved: invalid, skipped or failed.
  int get notSaved => invalid + skipped + failed;
}

class ImportJob {
  const ImportJob({
    required this.id,
    required this.fileName,
    this.filePath,
    required this.fileType,
    required this.status,
    required this.headers,
    this.mapping = const {},
    this.defaultBranchId,
    required this.totalRows,
    this.startedByName,
    this.createdAt,
    this.finishedAt,
    this.counts = const ImportCounts(),
    this.mine = true,
  });

  factory ImportJob.fromJson(Map<String, dynamic> j) => ImportJob(
    id: j['id'] as String,
    fileName: j['file_name'] as String? ?? '',
    filePath: j['file_path'] as String?,
    fileType: j['file_type'] as String? ?? 'csv',
    status: ImportStatus.fromCode(j['status'] as String?),
    headers: [for (final h in j['headers'] as List? ?? const []) h as String],
    mapping: {
      for (final e
          in (j['column_mapping'] as Map<String, dynamic>? ?? const {}).entries)
        e.key: e.value as String,
    },
    defaultBranchId: j['default_branch_id'] as String?,
    totalRows: _int(j['total_rows']),
    startedByName: j['started_by_name'] as String?,
    createdAt: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal(),
    finishedAt: DateTime.tryParse(j['finished_at'] as String? ?? '')?.toLocal(),
    counts: ImportCounts.fromJson(j['counts'] as Map<String, dynamic>?),
    mine: j['mine'] as bool? ?? true,
  );

  final String id;
  final String fileName;
  final String? filePath;
  final String fileType;
  final ImportStatus status;
  final List<String> headers;
  final Map<String, String> mapping;
  final String? defaultBranchId;
  final int totalRows;
  final String? startedByName;
  final DateTime? createdAt;
  final DateTime? finishedAt;
  final ImportCounts counts;

  /// Started by the signed-in user (only those can be opened).
  final bool mine;

  /// Every row has reached the server.
  bool get allStaged => counts.staged >= totalRows;
}

/// An existing record a row may already be. Details only when the record is
/// inside the importer's areas.
class ImportDuplicate {
  const ImportDuplicate({
    this.id,
    required this.inScope,
    this.name,
    this.fatherName,
    this.dateOfBirth,
    this.mobile,
    this.branch,
  });

  factory ImportDuplicate.fromJson(Map<String, dynamic> j) => ImportDuplicate(
    id: j['id'] as String?,
    inScope: j['in_scope'] as bool? ?? false,
    name: j['name'] as String?,
    fatherName: j['father_name'] as String?,
    dateOfBirth: j['date_of_birth'] as String?,
    mobile: j['mobile'] as String?,
    branch: j['branch'] as String?,
  );

  final String? id;
  final bool inScope;
  final String? name;
  final String? fatherName;
  final String? dateOfBirth;
  final String? mobile;
  final String? branch;
}

/// The row groups of the preview and summary.
enum ImportRowGroup { valid, invalid, duplicate, imported, skipped, failed }

class ImportRowView {
  const ImportRowView({
    required this.rowNumber,
    this.name,
    this.fatherName,
    this.dateOfBirth,
    this.mobile,
    this.place,
    this.raw = const {},
    this.errors = const [],
    this.warnings = const [],
    this.dupRow,
    this.duplicates = const [],
    this.decision = 'skip',
    this.failure,
    this.devoteeId,
  });

  factory ImportRowView.fromJson(Map<String, dynamic> j) => ImportRowView(
    rowNumber: _int(j['row_number']),
    name: j['name'] as String?,
    fatherName: j['father_name'] as String?,
    dateOfBirth: j['date_of_birth'] as String?,
    mobile: j['mobile'] as String?,
    place: j['place'] as String?,
    raw: {
      for (final e in (j['raw'] as Map<String, dynamic>? ?? const {}).entries)
        e.key: '${e.value}',
    },
    errors: [for (final e in j['errors'] as List? ?? const []) e as String],
    warnings: [for (final e in j['warnings'] as List? ?? const []) e as String],
    dupRow: (j['dup_row'] as num?)?.toInt(),
    duplicates: [
      for (final d in j['duplicates'] as List? ?? const [])
        ImportDuplicate.fromJson(d as Map<String, dynamic>),
    ],
    decision: j['decision'] as String? ?? 'skip',
    failure: j['failure'] as String?,
    devoteeId: j['devotee_id'] as String?,
  );

  final int rowNumber;
  final String? name;
  final String? fatherName;
  final String? dateOfBirth;
  final String? mobile;
  final String? place;
  final Map<String, String> raw;
  final List<String> errors;
  final List<String> warnings;
  final int? dupRow;
  final List<ImportDuplicate> duplicates;

  /// skip or import (duplicates only).
  final String decision;
  final String? failure;
  final String? devoteeId;
}

class ImportRowPage {
  const ImportRowPage({required this.total, required this.rows});

  factory ImportRowPage.fromJson(Map<String, dynamic> j) => ImportRowPage(
    total: _int(j['total']),
    rows: [
      for (final r in j['rows'] as List? ?? const [])
        ImportRowView.fromJson(r as Map<String, dynamic>),
    ],
  );

  final int total;
  final List<ImportRowView> rows;
}

class ImportTemplate {
  const ImportTemplate({
    required this.id,
    required this.name,
    required this.mapping,
  });

  factory ImportTemplate.fromJson(Map<String, dynamic> j) => ImportTemplate(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    mapping: {
      for (final e
          in (j['mapping'] as Map<String, dynamic>? ?? const {}).entries)
        e.key: e.value as String,
    },
  );

  final String id;
  final String name;
  final Map<String, String> mapping;
}

/// A row that was not saved, with the reason.
class FailedRow {
  const FailedRow({
    required this.rowNumber,
    required this.raw,
    required this.reason,
  });

  factory FailedRow.fromJson(Map<String, dynamic> j) => FailedRow(
    rowNumber: _int(j['row_number']),
    raw: {
      for (final e in (j['raw'] as Map<String, dynamic>? ?? const {}).entries)
        e.key: '${e.value}',
    },
    reason: j['reason'] as String? ?? '',
  );

  final int rowNumber;
  final Map<String, String> raw;
  final String reason;
}

class FailedRows {
  const FailedRows({required this.headers, required this.rows});

  factory FailedRows.fromJson(Map<String, dynamic> j) => FailedRows(
    headers: [for (final h in j['headers'] as List? ?? const []) h as String],
    rows: [
      for (final r in j['rows'] as List? ?? const [])
        FailedRow.fromJson(r as Map<String, dynamic>),
    ],
  );

  final List<String> headers;
  final List<FailedRow> rows;
}

/// What a file pick returned.
class PickedFile {
  const PickedFile(this.name, this.bytes);
  final String name;
  final List<int> bytes;
}
