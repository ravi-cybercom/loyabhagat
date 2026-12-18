import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'import_models.dart';
import 'import_repository.dart';
import 'spreadsheet_reader.dart';
import 'supabase_import_repository.dart';

final importRepositoryProvider = Provider<ImportRepository>(
  (ref) => SupabaseImportRepository(Supabase.instance.client),
);

final importFileServiceProvider = Provider<ImportFileService>(
  (ref) => const PlatformImportFileService(),
);

final importJobsProvider = FutureProvider.autoDispose<List<ImportJob>>(
  (ref) => ref.watch(importRepositoryProvider).jobs(),
);

final importJobProvider = FutureProvider.autoDispose.family<ImportJob, String>(
  (ref, id) => ref.watch(importRepositoryProvider).job(id),
);

final importTemplatesProvider =
    FutureProvider.autoDispose<List<ImportTemplate>>(
      (ref) => ref.watch(importRepositoryProvider).templates(),
    );

final importRowsProvider = FutureProvider.autoDispose
    .family<ImportRowPage, (String, ImportRowGroup, int)>(
      (ref, key) => ref
          .watch(importRepositoryProvider)
          .rows(key.$1, key.$2, offset: key.$3),
    );

/// Files read on this phone in this session, by import id, so the rows can be
/// sent without downloading the file again. After a restart the file comes
/// back from the imports bucket.
final importFileCacheProvider = Provider<Map<String, SpreadsheetData>>(
  (ref) => {},
);
