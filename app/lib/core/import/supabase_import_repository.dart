import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import 'import_models.dart';
import 'import_repository.dart';

const importBucket = 'imports';

class SupabaseImportRepository implements ImportRepository {
  SupabaseImportRepository(this._client);

  final SupabaseClient _client;

  StorageFileApi get _bucket => _client.storage.from(importBucket);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw AppException(e.message, code: e.code);
    } on StorageException catch (e) {
      throw AppException(e.message, code: e.statusCode);
    }
  }

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      _guard(() => _client.rpc<T>(fn, params: params));

  @override
  Future<List<ImportJob>> jobs() async => [
    for (final j in await _rpc<List<dynamic>>('import_job_list'))
      ImportJob.fromJson(j as Map<String, dynamic>),
  ];

  @override
  Future<ImportJob> job(String id) async => ImportJob.fromJson(
    await _rpc<Map<String, dynamic>>('import_job_get', {'p_job_id': id}),
  );

  @override
  Future<String> uploadFile(String fileName, Uint8List bytes) => _guard(
    () async {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) throw const AppException('Sign in again', code: '42501');
      final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
      final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
      final path = '$uid/$stamp-${Random().nextInt(1 << 30)}-$safe';
      await _bucket.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          upsert: false,
          contentType: safe.toLowerCase().endsWith('.xlsx')
              ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
              : 'text/csv',
        ),
      );
      return path;
    },
  );

  @override
  Future<Uint8List> downloadFile(String path) =>
      _guard(() => _bucket.download(path));

  @override
  Future<String> createJob({
    required String fileName,
    required String fileType,
    String? filePath,
    required List<String> headers,
    required int totalRows,
  }) => _rpc<String>('import_job_create', {
    'p': {
      'file_name': fileName,
      'file_type': fileType,
      'file_path': filePath,
      'headers': headers,
      'total_rows': totalRows,
    },
  });

  @override
  Future<ImportJob> setMapping(
    String jobId,
    Map<String, String> mapping, {
    String? defaultBranchId,
  }) async => ImportJob.fromJson(
    await _rpc<Map<String, dynamic>>('import_job_set_mapping', {
      'p_job_id': jobId,
      'p_mapping': mapping,
      'p_default_branch_id': defaultBranchId,
    }),
  );

  @override
  Future<ImportCounts> stageBatch(
    String jobId,
    List<(int, Map<String, String>)> rows,
  ) async => ImportCounts.fromJson(
    await _rpc<Map<String, dynamic>>('import_stage_batch', {
      'p_job_id': jobId,
      'p_rows': [
        for (final (n, values) in rows) {'row_number': n, 'values': values},
      ],
    }),
  );

  @override
  Future<ImportCounts> validate(String jobId, {int limit = 1000}) async =>
      ImportCounts.fromJson(
        await _rpc<Map<String, dynamic>>('import_validate', {
          'p_job_id': jobId,
          'p_limit': limit,
        }),
      );

  @override
  Future<ImportRowPage> rows(
    String jobId,
    ImportRowGroup group, {
    int offset = 0,
    int limit = 50,
  }) async => ImportRowPage.fromJson(
    await _rpc<Map<String, dynamic>>('import_rows', {
      'p_job_id': jobId,
      'p_state': group.name,
      'p_offset': offset,
      'p_limit': limit,
    }),
  );

  @override
  Future<ImportCounts> decide(
    String jobId,
    List<int>? rowNumbers,
    String decision,
  ) async => ImportCounts.fromJson(
    await _rpc<Map<String, dynamic>>('import_decide', {
      'p_job_id': jobId,
      'p_row_numbers': rowNumbers,
      'p_decision': decision,
    }),
  );

  @override
  Future<int> commitBatch(String jobId, {int limit = 200}) async {
    final j = await _rpc<Map<String, dynamic>>('import_commit_batch', {
      'p_job_id': jobId,
      'p_limit': limit,
    });
    return (j['remaining'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> cancel(String jobId) =>
      _rpc<void>('import_job_cancel', {'p_job_id': jobId});

  @override
  Future<FailedRows> failedRows(String jobId) async => FailedRows.fromJson(
    await _rpc<Map<String, dynamic>>('import_failed_rows', {'p_job_id': jobId}),
  );

  @override
  Future<List<ImportTemplate>> templates() async => [
    for (final t in await _rpc<List<dynamic>>('import_template_list'))
      ImportTemplate.fromJson(t as Map<String, dynamic>),
  ];

  @override
  Future<String> saveTemplate(String name, Map<String, String> mapping) =>
      _rpc<String>('import_template_save', {
        'p_name': name,
        'p_mapping': mapping,
      });

  @override
  Future<void> deleteTemplate(String id) =>
      _rpc<void>('import_template_delete', {'p_id': id});
}

/// The phone's file picker and save dialog.
class PlatformImportFileService implements ImportFileService {
  const PlatformImportFileService();

  @override
  Future<PickedFile?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
    );
    if (file == null) return null;
    return PickedFile(file.name, await file.xFile.readAsBytes());
  }

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'text/csv',
    );
    return uri != null;
  }
}
