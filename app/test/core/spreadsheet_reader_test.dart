import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loya_bhagat/core/import/import_fields.dart';
import 'package:loya_bhagat/core/import/spreadsheet_reader.dart';

SpreadsheetData csv(String text, {String name = 'people.csv'}) =>
    readSpreadsheet(
      SpreadsheetSource(name, Uint8List.fromList(utf8.encode(text))),
    );

Uint8List xlsx({
  required String sheet,
  List<String> shared = const [],
  String? styles,
}) {
  final a = Archive();
  void add(String name, String text) {
    final b = utf8.encode(text);
    a.addFile(ArchiveFile(name, b.length, b));
  }

  add(
    'xl/workbook.xml',
    '<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Devotees" sheetId="1" r:id="rId7"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId7" Type="worksheet" Target="worksheets/data.xml"/></Relationships>',
  );
  add('xl/worksheets/data.xml', sheet);
  if (shared.isNotEmpty) {
    add(
      'xl/sharedStrings.xml',
      '<?xml version="1.0"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '${shared.map((s) => '<si><t>$s</t></si>').join()}</sst>',
    );
  }
  if (styles != null) add('xl/styles.xml', styles);
  return Uint8List.fromList(ZipEncoder().encode(a));
}

void main() {
  group('csv', () {
    test('quotes, line breaks in quotes, blank rows and a BOM', () {
      final d = csv(
        '\uFEFFFirst name,Surname,Notes\r\n'
        'Ravi,Shah,"Lives near ""the"" temple, Ahmedabad"\r\n'
        '\r\n'
        ',,\r\n'
        'Meena,Desai,"two\nlines"\r\n',
      );
      expect(d.fileType, 'csv');
      expect(d.headers, ['First name', 'Surname', 'Notes']);
      expect(d.rows.length, 2);
      expect(d.rows[0][2], 'Lives near "the" temple, Ahmedabad');
      expect(d.rows[1][2], 'two\nlines');
      expect(d.rowMap(0), {
        'First name': 'Ravi',
        'Surname': 'Shah',
        'Notes': 'Lives near "the" temple, Ahmedabad',
      });
    });

    test('semicolons and tabs are understood', () {
      expect(csv('a;b\n1;2\n').rows.single, ['1', '2']);
      expect(csv('a\tb\n1\t2\n').rows.single, ['1', '2']);
    });

    test('headings are made unique and empty ones get a name', () {
      final d = csv('Name,name,,Mobile\nA,B,C,D,E\n');
      expect(d.headers, ['Name', 'name (2)', 'Column C', 'Mobile', 'Column E']);
      expect(d.rowMap(0)['Column E'], 'E');
    });

    test('short rows are padded and blank cells left out of rowMap', () {
      final d = csv('a,b,c\n1\n');
      expect(d.rows.single, ['1', '', '']);
      expect(d.rowMap(0), {'a': '1'});
    });

    test('Gujarati text survives', () {
      final d = csv('નામ,અટક\nરવિ,શાહ\n');
      expect(d.rowMap(0), {'નામ': 'રવિ', 'અટક': 'શાહ'});
    });
  });

  group('refusals', () {
    test('other file types', () {
      expect(
        () => csv('x', name: 'people.pdf'),
        throwsA(
          isA<SpreadsheetException>().having(
            (e) => e.code,
            'code',
            'unsupported',
          ),
        ),
      );
    });
    test('no rows under the headings', () {
      expect(
        () => csv('a,b\n\n'),
        throwsA(
          isA<SpreadsheetException>().having((e) => e.code, 'code', 'empty'),
        ),
      );
      expect(
        () => csv(''),
        throwsA(
          isA<SpreadsheetException>().having((e) => e.code, 'code', 'empty'),
        ),
      );
    });
    test('more than 50,000 rows', () {
      final b = StringBuffer('a\n');
      for (var i = 0; i <= maxImportRows; i++) {
        b.writeln(i);
      }
      expect(
        () => csv(b.toString()),
        throwsA(
          isA<SpreadsheetException>().having(
            (e) => e.code,
            'code',
            'too_many_rows',
          ),
        ),
      );
    });
    test('a broken xlsx', () {
      expect(
        () => readSpreadsheet(
          SpreadsheetSource('x.xlsx', Uint8List.fromList([1, 2, 3])),
        ),
        throwsA(
          isA<SpreadsheetException>().having(
            (e) => e.code,
            'code',
            'unreadable',
          ),
        ),
      );
    });
  });

  test('xlsx: shared strings, a date cell, a long number and a gap', () {
    const styles =
        '<?xml version="1.0"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<numFmts count="1"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/></numFmts>'
        '<cellXfs count="2"><xf numFmtId="0"/><xf numFmtId="164"/></cellXfs></styleSheet>';
    const sheet =
        '<?xml version="1.0"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
        '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c>'
        '<c r="C1" t="s"><v>2</v></c><c r="D1" t="s"><v>3</v></c></row>'
        '<row r="2"><c r="A2" t="s"><v>4</v></c><c r="B2" s="1"><v>30000</v></c>'
        '<c r="D2"><v>9876543210</v></c></row>'
        '<row r="3"><c r="A3" t="inlineStr"><is><t>Meena</t></is></c><c r="C3"><v>42</v></c></row>'
        '</sheetData></worksheet>';
    final d = readSpreadsheet(
      SpreadsheetSource(
        'people.xlsx',
        xlsx(
          sheet: sheet,
          shared: ['First name', 'Date of birth', 'Age', 'Mobile', 'Ravi'],
          styles: styles,
        ),
      ),
    );
    expect(d.fileType, 'xlsx');
    expect(d.headers, ['First name', 'Date of birth', 'Age', 'Mobile']);
    expect(d.rows[0], ['Ravi', '1982-02-18', '', '9876543210']);
    expect(d.rows[1], ['Meena', '', '42', '']);
  });

  test('toCsv quotes what needs it and starts with a BOM', () {
    final text = toCsv(
      ['Row', 'Name', 'Reason'],
      [
        ['2', 'Shah, Ravi', 'Gender "x" is not known'],
      ],
    );
    expect(text.startsWith('\uFEFF'), isTrue);
    expect(text.substring(1).trim().split('\n'), [
      'Row,Name,Reason',
      '2,"Shah, Ravi","Gender ""x"" is not known"',
    ]);
    expect(csv(text).rows.single, [
      '2',
      'Shah, Ravi',
      'Gender "x" is not known',
    ]);
  });

  group('mapping', () {
    test('guesses from common headings', () {
      final m = guessMapping([
        'First Name',
        'SURNAME',
        'Sex',
        'Mobile No.',
        'Branch',
        'Something else',
      ]);
      expect(m['first_name'], 'First Name');
      expect(m['surname'], 'SURNAME');
      expect(m['gender'], 'Sex');
      expect(m['branch'], 'Branch');
      expect(m.containsValue('Something else'), isFalse);
    });

    test('required fields; a default branch stands in for the column', () {
      expect(missingRequired({}, hasDefaultBranch: false), [
        'first_name',
        'surname',
        'gender',
        'branch',
      ]);
      expect(
        missingRequired({
          'first_name': 'a',
          'surname': 'b',
          'gender': 'c',
        }, hasDefaultBranch: true),
        isEmpty,
      );
    });

    test('a saved mapping keeps only headings this file has', () {
      expect(
        fitMapping(
          {'first_name': 'Name', 'surname': 'Gone', 'bogus': 'Name'},
          ['Name'],
        ),
        {'first_name': 'Name'},
      );
    });
  });
}
