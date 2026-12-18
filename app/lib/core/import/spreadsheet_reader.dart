import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

/// The most rows one file may have; the server refuses more.
const maxImportRows = 50000;

/// A spreadsheet read into memory: the heading row and the data rows, every
/// cell as text. Dates in Excel cells come out as YYYY-MM-DD.
class SpreadsheetData {
  const SpreadsheetData({
    required this.fileType,
    required this.headers,
    required this.rows,
  });

  /// csv or xlsx.
  final String fileType;
  final List<String> headers;

  /// Data rows without blank ones; each has one value per heading.
  final List<List<String>> rows;

  /// Row [index] (from 0) as heading -> value, leaving out blank cells.
  Map<String, String> rowMap(int index) => {
    for (var c = 0; c < headers.length; c++)
      if (rows[index][c].trim().isNotEmpty) headers[c]: rows[index][c].trim(),
  };
}

/// Why a file could not be read. [code] picks the message the app shows.
class SpreadsheetException implements Exception {
  const SpreadsheetException(this.code);

  /// unsupported, empty, too_many_rows or unreadable.
  final String code;

  @override
  String toString() => 'SpreadsheetException($code)';
}

/// What [readSpreadsheet] needs, in one object so it can run in an isolate.
class SpreadsheetSource {
  const SpreadsheetSource(this.fileName, this.bytes);
  final String fileName;
  final Uint8List bytes;
}

/// The file type from its name: csv or xlsx, or null for anything else.
String? spreadsheetType(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.csv') || lower.endsWith('.txt')) return 'csv';
  if (lower.endsWith('.xlsx')) return 'xlsx';
  return null;
}

/// Read a CSV or XLSX file. Throws [SpreadsheetException].
SpreadsheetData readSpreadsheet(SpreadsheetSource source) {
  final type = spreadsheetType(source.fileName);
  if (type == null) throw const SpreadsheetException('unsupported');
  final List<List<String>> table;
  try {
    table = type == 'csv'
        ? parseCsv(_decodeText(source.bytes))
        : _readXlsx(source.bytes);
  } on SpreadsheetException {
    rethrow;
  } catch (_) {
    throw const SpreadsheetException('unreadable');
  }
  return _toData(type, table);
}

SpreadsheetData _toData(String type, List<List<String>> table) {
  bool blank(List<String> r) => r.every((c) => c.trim().isEmpty);
  final start = table.indexWhere((r) => !blank(r));
  if (start < 0) throw const SpreadsheetException('empty');
  final rawHeaders = table[start];
  final data = [
    for (final r in table.skip(start + 1))
      if (!blank(r)) r,
  ];
  if (data.isEmpty) throw const SpreadsheetException('empty');
  if (data.length > maxImportRows) {
    throw const SpreadsheetException('too_many_rows');
  }
  var width = rawHeaders.length;
  for (final r in data) {
    if (r.length > width) width = r.length;
  }
  // Every column gets a heading, and no two headings are the same.
  final seen = <String, int>{};
  final headers = <String>[];
  for (var c = 0; c < width; c++) {
    var h = c < rawHeaders.length ? rawHeaders[c].trim() : '';
    if (h.isEmpty) h = 'Column ${columnLetters(c)}';
    final n = (seen[h.toLowerCase()] ?? 0) + 1;
    seen[h.toLowerCase()] = n;
    headers.add(n == 1 ? h : '$h ($n)');
  }
  return SpreadsheetData(
    fileType: type,
    headers: headers,
    rows: [
      for (final r in data)
        [for (var c = 0; c < width; c++) c < r.length ? r[c] : ''],
    ],
  );
}

String _decodeText(Uint8List bytes) {
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  return utf8.decode(bytes.sublist(start), allowMalformed: true);
}

/// Parse CSV text. Handles quotes, doubled quotes inside quotes, line breaks
/// inside quotes, and files that use semicolons or tabs instead of commas.
List<List<String>> parseCsv(String text) {
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final firstLine = text.split(RegExp(r'\r?\n')).first;
  var sep = ',';
  var best = ','.allMatches(firstLine).length;
  for (final s in [';', '\t']) {
    final n = s.allMatches(firstLine).length;
    if (n > best) {
      best = n;
      sep = s;
    }
  }
  final sepCode = sep.codeUnitAt(0);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var i = 0;
  while (i < text.length) {
    final ch = text.codeUnitAt(i);
    if (quoted) {
      if (ch == 0x22) {
        if (i + 1 < text.length && text.codeUnitAt(i + 1) == 0x22) {
          cell.writeCharCode(0x22);
          i += 2;
          continue;
        }
        quoted = false;
      } else {
        cell.writeCharCode(ch);
      }
    } else if (ch == 0x22 && cell.isEmpty) {
      quoted = true;
    } else if (ch == sepCode) {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == 0x0A || ch == 0x0D) {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
      if (ch == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) {
        i++;
      }
    } else {
      cell.writeCharCode(ch);
    }
    i++;
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows;
}

/// A, B, ... Z, AA, AB for a column index from 0.
String columnLetters(int index) {
  var n = index + 1;
  final out = StringBuffer();
  final letters = <String>[];
  while (n > 0) {
    final r = (n - 1) % 26;
    letters.insert(0, String.fromCharCode(65 + r));
    n = (n - 1) ~/ 26;
  }
  out.writeAll(letters);
  return out.toString();
}

int _columnIndex(String cellRef) {
  var n = 0;
  for (final ch in cellRef.codeUnits) {
    if (ch < 65 || ch > 90) break;
    n = n * 26 + (ch - 64);
  }
  return n - 1;
}

/// Built-in Excel number formats that show dates.
const _dateFormatIds = {14, 15, 16, 17, 22, 27, 30, 36, 45, 46, 47, 50, 57};

bool _isDateFormat(String code) {
  final plain = code
      .replaceAll(RegExp(r'"[^"]*"'), '')
      .replaceAll(RegExp(r'\[[^\]]*\]'), '')
      .toLowerCase();
  return plain.contains('d') || plain.contains('y');
}

List<List<String>> _readXlsx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  String? text(String name) {
    final f = archive.findFile(name);
    final b = f?.readBytes();
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }

  // The first sheet in the workbook.
  var sheetPath = 'xl/worksheets/sheet1.xml';
  final workbook = text('xl/workbook.xml');
  final rels = text('xl/_rels/workbook.xml.rels');
  if (workbook != null && rels != null) {
    final sheet = XmlDocument.parse(workbook).descendants
        .whereType<XmlElement>()
        .where((e) => e.localName == 'sheet');
    if (sheet.isNotEmpty) {
      final rid = sheet.first.attributes
          .where((a) => a.localName == 'id')
          .map((a) => a.value)
          .firstOrNull;
      for (final r in XmlDocument.parse(
        rels,
      ).descendants.whereType<XmlElement>()) {
        if (r.localName == 'Relationship' && r.getAttribute('Id') == rid) {
          var target = r.getAttribute('Target') ?? '';
          if (target.startsWith('/')) {
            target = target.substring(1);
          } else {
            target = 'xl/$target';
          }
          sheetPath = target;
        }
      }
    }
  }

  // Shared strings.
  final shared = <String>[];
  final sst = text('xl/sharedStrings.xml');
  if (sst != null) {
    for (final si in XmlDocument.parse(
      sst,
    ).descendants.whereType<XmlElement>().where((e) => e.localName == 'si')) {
      final b = StringBuffer();
      for (final t in si.descendants.whereType<XmlElement>()) {
        if (t.localName == 't' && t.parentElement?.localName != 'rPh') {
          b.write(t.innerText);
        }
      }
      shared.add(b.toString());
    }
  }

  // Which cell styles show dates.
  final dateStyles = <int>{};
  final styles = text('xl/styles.xml');
  if (styles != null) {
    final doc = XmlDocument.parse(styles);
    final custom = <int, String>{};
    for (final f in doc.descendants.whereType<XmlElement>().where(
      (e) => e.localName == 'numFmt',
    )) {
      final id = int.tryParse(f.getAttribute('numFmtId') ?? '');
      if (id != null) custom[id] = f.getAttribute('formatCode') ?? '';
    }
    final xfs = doc.descendants
        .whereType<XmlElement>()
        .where((e) => e.localName == 'cellXfs')
        .firstOrNull;
    if (xfs != null) {
      var i = 0;
      for (final xf in xfs.childElements.where((e) => e.localName == 'xf')) {
        final id = int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0;
        if (_dateFormatIds.contains(id) ||
            (custom[id] != null && _isDateFormat(custom[id]!))) {
          dateStyles.add(i);
        }
        i++;
      }
    }
  }

  final sheetText = text(sheetPath);
  if (sheetText == null) throw const SpreadsheetException('unreadable');

  final rows = <List<String>>[];
  List<String>? row;
  var col = 0;
  String? type;
  int? style;
  StringBuffer? value;
  var inValue = false;
  var nextRowIndex = 0;

  void finishCell() {
    if (row == null || value == null) return;
    var v = value.toString();
    if (type == 's') {
      final i = int.tryParse(v);
      v = i != null && i < shared.length ? shared[i] : '';
    } else if (type == 'b') {
      v = v == '1' ? 'TRUE' : 'FALSE';
    } else if (type == null || type == 'n') {
      v = _numberText(v, style != null && dateStyles.contains(style));
    }
    final r = row;
    while (r.length < col) {
      r.add('');
    }
    if (r.length == col) {
      r.add(v);
    } else {
      r[col] = v;
    }
  }

  for (final e in parseEvents(sheetText)) {
    if (e is XmlStartElementEvent) {
      switch (e.localName) {
        case 'row':
          final r = int.tryParse(
            e.attributes.where((a) => a.localName == 'r').firstOrNull?.value ??
                '',
          );
          // Keep blank rows between filled ones so numbering stays right.
          final index = r == null ? nextRowIndex : r - 1;
          while (rows.length < index) {
            rows.add(<String>[]);
          }
          row = <String>[];
          rows.add(row);
          nextRowIndex = index + 1;
          col = 0;
          if (e.isSelfClosing) row = null;
        case 'c':
          final ref = e.attributes
              .where((a) => a.localName == 'r')
              .firstOrNull
              ?.value;
          if (ref != null) col = _columnIndex(ref);
          type = e.attributes
              .where((a) => a.localName == 't')
              .firstOrNull
              ?.value;
          style = int.tryParse(
            e.attributes.where((a) => a.localName == 's').firstOrNull?.value ??
                '',
          );
          value = StringBuffer();
          if (e.isSelfClosing) {
            value = null;
            col++;
          }
        case 'v' || 't':
          inValue = value != null && !e.isSelfClosing;
      }
    } else if (e is XmlEndElementEvent) {
      switch (e.localName) {
        case 'v' || 't':
          inValue = false;
        case 'c':
          finishCell();
          value = null;
          col++;
        case 'row':
          row = null;
      }
    } else if (inValue && e is XmlTextEvent) {
      value?.write(e.value);
    } else if (inValue && e is XmlCDATAEvent) {
      value?.write(e.value);
    }
  }
  return rows;
}

/// A number cell as text: a date as YYYY-MM-DD when its style shows a date,
/// whole numbers without ".0" or an exponent (so phone numbers survive).
String _numberText(String v, bool isDate) {
  final d = double.tryParse(v);
  if (d == null) return v;
  if (isDate && d > 0 && d < 2958466) {
    final date = DateTime.utc(1899, 12, 30).add(Duration(days: d.floor()));
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }
  if (d == d.roundToDouble() && d.abs() < 1e15) return d.toStringAsFixed(0);
  return v;
}

/// CSV text for the failed-rows file: the original headings plus a reason
/// column, each value quoted when needed. Starts with a byte-order mark so
/// Excel reads Gujarati correctly.
String toCsv(List<String> headers, List<List<String>> rows) {
  String q(String v) {
    if (v.contains(RegExp(r'[",\r\n]')) ||
        v.startsWith(' ') ||
        v.endsWith(' ')) {
      return '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  final b = StringBuffer('\uFEFF');
  b.writeln(headers.map(q).join(','));
  for (final r in rows) {
    b.writeln(r.map(q).join(','));
  }
  return b.toString();
}
