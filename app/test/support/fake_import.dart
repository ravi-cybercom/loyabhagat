import 'dart:typed_data';

import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/import/import_models.dart';
import 'package:loya_bhagat/core/import/import_repository.dart';

/// One row held by [FakeImportRepository].
class _FakeRow {
  _FakeRow(this.number, this.values);
  final int number;
  final Map<String, String> values;
  String state = 'staged';
  String decision = 'skip';
  String? error;
}

class _FakeJob {
  _FakeJob(this.job);
  ImportJob job;
  final rows = <int, _FakeRow>{};
}

/// In-memory ImportRepository. A row is invalid when its mapped first name
/// is empty and a duplicate when its mapped mobile is "9999999999".
class FakeImportRepository implements ImportRepository {
  FakeImportRepository({List<ImportJob> jobs = const [], this.templateList})
    : _jobs = {for (final j in jobs) j.id: _FakeJob(j)};

  final Map<String, _FakeJob> _jobs;
  List<ImportTemplate>? templateList;
  final uploads = <String>[];
  final calls = <String>[];
  final decisions = <(List<int>?, String)>[];
  final savedTemplates = <String, Map<String, String>>{};
  int _next = 0;

  ImportCounts _counts(_FakeJob f) {
    int n(String s) => f.rows.values.where((r) => r.state == s).length;
    final dupImport = f.rows.values
        .where((r) => r.state == 'duplicate' && r.decision == 'import')
        .length;
    return ImportCounts(
      staged: f.rows.length,
      unchecked: n('staged'),
      valid: n('valid'),
      invalid: n('invalid'),
      duplicate: n('duplicate'),
      toImport: n('valid') + dupImport,
      imported: n('imported'),
      skipped: n('skipped'),
      failed: n('failed'),
    );
  }

  ImportJob _refresh(
    _FakeJob f, {
    ImportStatus? status,
    Map<String, String>? mapping,
    String? branch,
  }) {
    final j = f.job;
    return f.job = ImportJob(
      id: j.id,
      fileName: j.fileName,
      filePath: j.filePath,
      fileType: j.fileType,
      status: status ?? j.status,
      headers: j.headers,
      mapping: mapping ?? j.mapping,
      defaultBranchId: branch ?? j.defaultBranchId,
      totalRows: j.totalRows,
      startedByName: j.startedByName,
      createdAt: j.createdAt,
      counts: f.rows.isEmpty ? j.counts : _counts(f),
      mine: j.mine,
    );
  }

  _FakeJob _get(String id) =>
      _jobs[id] ?? (throw const AppException('Import not found.'));

  String? _value(_FakeJob f, _FakeRow r, String field) {
    final h = f.job.mapping[field];
    final v = h == null ? null : r.values[h]?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  @override
  Future<List<ImportJob>> jobs() async => [for (final f in _jobs.values) f.job];

  @override
  Future<ImportJob> job(String id) async => _get(id).job;

  @override
  Future<String> uploadFile(String fileName, Uint8List bytes) async {
    uploads.add(fileName);
    return 'me/$fileName';
  }

  @override
  Future<Uint8List> downloadFile(String path) async =>
      throw const AppException('No file.');

  @override
  Future<String> createJob({
    required String fileName,
    required String fileType,
    String? filePath,
    required List<String> headers,
    required int totalRows,
  }) async {
    final id = 'job${++_next}';
    _jobs[id] = _FakeJob(
      ImportJob(
        id: id,
        fileName: fileName,
        filePath: filePath,
        fileType: fileType,
        status: ImportStatus.mapping,
        headers: headers,
        totalRows: totalRows,
      ),
    );
    calls.add('create');
    return id;
  }

  @override
  Future<ImportJob> setMapping(
    String jobId,
    Map<String, String> mapping, {
    String? defaultBranchId,
  }) async {
    final f = _get(jobId);
    for (final r in f.rows.values) {
      r.state = 'staged';
      r.decision = 'skip';
    }
    calls.add('mapping');
    return _refresh(
      f,
      status: ImportStatus.validating,
      mapping: mapping,
      branch: defaultBranchId,
    );
  }

  @override
  Future<ImportCounts> stageBatch(
    String jobId,
    List<(int, Map<String, String>)> rows,
  ) async {
    final f = _get(jobId);
    for (final (n, v) in rows) {
      f.rows[n] = _FakeRow(n, v);
    }
    calls.add('stage ${rows.length}');
    return _refresh(f).counts;
  }

  @override
  Future<ImportCounts> validate(String jobId, {int limit = 1000}) async {
    final f = _get(jobId);
    for (final r in f.rows.values.where((r) => r.state == 'staged')) {
      if (_value(f, r, 'first_name') == null) {
        r.state = 'invalid';
        r.error = 'First name is missing';
      } else if (_value(f, r, 'mobile') == '9999999999') {
        r.state = 'duplicate';
      } else {
        r.state = 'valid';
      }
    }
    calls.add('validate');
    return _refresh(f, status: ImportStatus.ready).counts;
  }

  ImportRowView _view(_FakeJob f, _FakeRow r) => ImportRowView(
    rowNumber: r.number,
    name: [
      _value(f, r, 'first_name'),
      _value(f, r, 'surname'),
    ].whereType<String>().join(' '),
    mobile: _value(f, r, 'mobile'),
    raw: r.values,
    errors: [if (r.error != null && r.state == 'invalid') r.error!],
    decision: r.decision,
    duplicates: r.state == 'duplicate'
        ? const [ImportDuplicate(id: 'd1', inScope: true, name: 'Ravi Shah')]
        : const [],
  );

  @override
  Future<ImportRowPage> rows(
    String jobId,
    ImportRowGroup group, {
    int offset = 0,
    int limit = 50,
  }) async {
    final f = _get(jobId);
    final list = f.rows.values.where((r) => r.state == group.name).toList();
    return ImportRowPage(
      total: list.length,
      rows: [for (final r in list.skip(offset).take(limit)) _view(f, r)],
    );
  }

  @override
  Future<ImportCounts> decide(
    String jobId,
    List<int>? rowNumbers,
    String decision,
  ) async {
    final f = _get(jobId);
    decisions.add((rowNumbers, decision));
    for (final r in f.rows.values.where((r) => r.state == 'duplicate')) {
      if (rowNumbers == null || rowNumbers.contains(r.number)) {
        r.decision = decision;
      }
    }
    return _refresh(f).counts;
  }

  @override
  Future<int> commitBatch(String jobId, {int limit = 200}) async {
    final f = _get(jobId);
    calls.add('commit');
    if (f.job.status == ImportStatus.ready) {
      _refresh(f, status: ImportStatus.importing);
      return _counts(f).toImport;
    }
    var n = 0;
    for (final r in f.rows.values) {
      final go =
          r.state == 'valid' ||
          (r.state == 'duplicate' && r.decision == 'import');
      if (go && n < limit) {
        r.state = 'imported';
        n++;
      }
    }
    final left = _counts(f).toImport;
    if (left == 0) {
      for (final r in f.rows.values.where((r) => r.state == 'duplicate')) {
        r.state = 'skipped';
      }
      _refresh(f, status: ImportStatus.done);
    } else {
      _refresh(f);
    }
    return left;
  }

  @override
  Future<void> cancel(String jobId) async {
    calls.add('cancel');
    _refresh(_get(jobId), status: ImportStatus.cancelled);
  }

  @override
  Future<FailedRows> failedRows(String jobId) async {
    final f = _get(jobId);
    return FailedRows(
      headers: f.job.headers,
      rows: [
        for (final r in f.rows.values)
          if (r.state == 'invalid' || r.state == 'skipped')
            FailedRow(
              rowNumber: r.number,
              raw: r.values,
              reason: r.state == 'invalid'
                  ? r.error!
                  : 'Possible duplicate, skipped',
            ),
      ],
    );
  }

  @override
  Future<List<ImportTemplate>> templates() async => templateList ?? const [];

  @override
  Future<String> saveTemplate(String name, Map<String, String> mapping) async {
    savedTemplates[name] = mapping;
    return 't-$name';
  }

  @override
  Future<void> deleteTemplate(String id) async {}
}

/// Hands back [file] when asked to pick, and keeps what was saved.
class FakeImportFileService implements ImportFileService {
  FakeImportFileService({this.file});

  PickedFile? file;
  final saved = <String, Uint8List>{};

  @override
  Future<PickedFile?> pick() async => file;

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved[fileName] = bytes;
    return true;
  }
}
