import 'dart:typed_data';

import 'import_models.dart';

/// Imports. The database checks every row and decides who may import; this
/// class only asks.
abstract interface class ImportRepository {
  Future<List<ImportJob>> jobs();
  Future<ImportJob> job(String id);

  /// Upload the original file to the private imports bucket and return its
  /// path (in the user's own folder).
  Future<String> uploadFile(String fileName, Uint8List bytes);
  Future<Uint8List> downloadFile(String path);

  Future<String> createJob({
    required String fileName,
    required String fileType,
    String? filePath,
    required List<String> headers,
    required int totalRows,
  });
  Future<ImportJob> setMapping(
    String jobId,
    Map<String, String> mapping, {
    String? defaultBranchId,
  });

  /// Rows as (row number, heading -> value), at most 1,000 a call.
  Future<ImportCounts> stageBatch(
    String jobId,
    List<(int, Map<String, String>)> rows,
  );
  Future<ImportCounts> validate(String jobId, {int limit = 1000});
  Future<ImportRowPage> rows(
    String jobId,
    ImportRowGroup group, {
    int offset = 0,
    int limit = 50,
  });

  /// [rowNumbers] null means every duplicate.
  Future<ImportCounts> decide(
    String jobId,
    List<int>? rowNumbers,
    String decision,
  );

  /// Returns the rows still to save after this batch.
  Future<int> commitBatch(String jobId, {int limit = 200});
  Future<void> cancel(String jobId);
  Future<FailedRows> failedRows(String jobId);

  Future<List<ImportTemplate>> templates();
  Future<String> saveTemplate(String name, Map<String, String> mapping);
  Future<void> deleteTemplate(String id);
}

/// Picking the spreadsheet and saving the failed-rows file, behind an
/// interface so tests need no platform plugin.
abstract interface class ImportFileService {
  /// null when the person cancels.
  Future<PickedFile?> pick();

  /// Returns false when the person cancels.
  Future<bool> save(String fileName, Uint8List bytes);
}
