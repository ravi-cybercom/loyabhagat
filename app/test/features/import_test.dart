import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/auth/permissions.dart';
import 'package:loya_bhagat/core/import/import_models.dart';

import '../support/fake_import.dart';
import '../support/pump.dart';

void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> openImports(WidgetTester tester) async {
  await tester.tap(find.text('Menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('menu-import')));
  await tester.pumpAndSettle();
}

const _csv =
    'First name,Surname,Gender,Mobile,Branch\n'
    'Ravi,Shah,M,9876543210,AMD-01\n'
    ',Patel,F,,AMD-01\n'
    'Meena,Desai,F,9999999999,AMD-01\n';

PickedFile _file(String name, String text) =>
    PickedFile(name, utf8.encode(text));

void main() {
  testWidgets('the menu shows imports only with the permission', (
    tester,
  ) async {
    await pumpSignedIn(tester, {Permission.devoteeRead});
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-import')), findsNothing);
  });

  testWidgets('history lists earlier imports', (tester) async {
    final repo = FakeImportRepository(
      jobs: const [
        ImportJob(
          id: 'old',
          fileName: 'april.csv',
          fileType: 'csv',
          status: ImportStatus.done,
          headers: ['Name'],
          totalRows: 10,
          counts: ImportCounts(imported: 8, invalid: 2),
        ),
      ],
    );
    await pumpSignedIn(tester, {Permission.importRun}, imports: repo);
    await openImports(tester);
    expect(find.byKey(const Key('import-history')), findsOneWidget);
    expect(find.byKey(const Key('import-job-old')), findsOneWidget);
    expect(find.text('april.csv'), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-job-old')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-summary')), findsOneWidget);
    expect(find.text('8 devotees added'), findsOneWidget);
  });

  testWidgets('an empty history says how to start', (tester) async {
    await pumpSignedIn(tester, {Permission.importRun});
    await openImports(tester);
    expect(find.textContaining('No imports yet'), findsOneWidget);
  });

  testWidgets('a file of the wrong type is refused with a plain message', (
    tester,
  ) async {
    final files = FakeImportFileService(file: _file('people.pdf', 'x'));
    await pumpSignedIn(tester, {Permission.importRun}, importFiles: files);
    await openImports(tester);
    await tester.tap(find.byKey(const Key('import-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-pick')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-file-error')), findsOneWidget);
    expect(find.textContaining('Older .xls'), findsOneWidget);
    expect(find.byKey(const Key('import-start')), findsNothing);
  });

  testWidgets('a required column left out blocks the start', (tester) async {
    tallScreen(tester);
    final files = FakeImportFileService(
      file: _file('people.csv', 'Name,Village\nRavi,Ode\n'),
    );
    await pumpSignedIn(tester, {Permission.importRun}, importFiles: files);
    await openImports(tester);
    await tester.tap(find.byKey(const Key('import-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-pick')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-missing')), findsOneWidget);
    final start = tester.widget<FilledButton>(
      find.byKey(const Key('import-start')),
    );
    expect(start.onPressed, isNull);
  });

  testWidgets('pick, check, decide, save and download the rows not saved', (
    tester,
  ) async {
    tallScreen(tester);
    final repo = FakeImportRepository();
    final files = FakeImportFileService(file: _file('people.csv', _csv));
    await pumpSignedIn(
      tester,
      {Permission.importRun},
      imports: repo,
      importFiles: files,
    );
    await openImports(tester);
    await tester.tap(find.byKey(const Key('import-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-pick')));
    await tester.pumpAndSettle();

    expect(find.text('3 rows, 5 columns'), findsOneWidget);
    expect(find.byKey(const Key('import-missing')), findsNothing);

    await tester.tap(find.byKey(const Key('import-start')));
    await tester.pumpAndSettle();

    expect(repo.uploads, ['people.csv']);
    expect(repo.calls.take(4), ['create', 'mapping', 'stage 3', 'validate']);
    expect(find.byKey(const Key('import-preview-summary')), findsOneWidget);
    expect(
      find.textContaining('1 ready, 1 with problems, 1 may already exist'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('import-row-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-tab-invalid')));
    await tester.pumpAndSettle();
    expect(find.text('• First name is missing'), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-tab-duplicate')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-row-3')), findsOneWidget);
    expect(find.textContaining('Ravi Shah'), findsOneWidget);

    await tester.tap(find.byKey(const Key('dup-3-import')));
    await tester.pumpAndSettle();
    expect(repo.decisions.single.$1, [3]);
    expect(repo.decisions.single.$2, 'import');

    await tester.tap(find.byKey(const Key('import-commit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-commit-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('import-summary')), findsOneWidget);
    expect(find.text('2 devotees added'), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-download-failed')));
    await tester.pumpAndSettle();
    final saved = files.saved['people-not-imported.csv'];
    expect(saved, isNotNull);
    expect(saved!.take(3), [0xEF, 0xBB, 0xBF]);
    final lines = utf8.decode(saved.sublist(3)).trim().split('\n');
    expect(
      lines.first,
      'Row,First name,Surname,Gender,Mobile,Branch,Why it was not saved',
    );
    expect(lines[1], '2,,Patel,F,,AMD-01,First name is missing');
    expect(lines.length, 2);
  });

  testWidgets('an import can be cancelled before saving', (tester) async {
    tallScreen(tester);
    final repo = FakeImportRepository();
    final files = FakeImportFileService(file: _file('people.csv', _csv));
    await pumpSignedIn(
      tester,
      {Permission.importRun},
      imports: repo,
      importFiles: files,
    );
    await openImports(tester);
    await tester.tap(find.byKey(const Key('import-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-start')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('import-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-cancel-confirm')));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'cancel');
    expect(repo.calls, isNot(contains('commit')));
  });
}
