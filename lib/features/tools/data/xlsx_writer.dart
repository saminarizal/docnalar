import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'ooxml.dart';

/// [sheets] maps a sheet name to its rows of cell text.
Future<Uint8List> writeXlsx(Map<String, List<List<String>>> sheets) =>
    Isolate.run(() => buildXlsx(sheets));

/// "A" for 0, "AA" for 26.
String columnName(int index) {
  var n = index + 1;
  var name = '';
  while (n > 0) {
    n--;
    name = String.fromCharCode(65 + n % 26) + name;
    n ~/= 26;
  }
  return name;
}

/// Only plain whole numbers become numbers. Longer ones, such as a NIK, and
/// ones with a leading zero, such as a phone number, would lose digits, and
/// "1.500" can mean two things.
final _number = RegExp(r'^-?(0|[1-9]\d{0,10})$');

Uint8List buildXlsx(Map<String, List<List<String>>> sheets) {
  const ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"';
  final out = OoxmlWriter();
  final names = sheets.keys.toList();
  for (var s = 0; s < names.length; s++) {
    final rows = sheets[names[s]]!;
    final columns = rows.fold(1, (n, r) => math.max(n, r.length));
    final widths = [
      for (var c = 0; c < columns; c++)
        rows
            .map((r) => c < r.length ? r[c].length : 0)
            .fold(6, math.max)
            .clamp(6, 60),
    ];
    final data = StringBuffer();
    for (var r = 0; r < rows.length; r++) {
      data.write('<row r="${r + 1}">');
      for (var c = 0; c < rows[r].length; c++) {
        final value = rows[r][c];
        if (value.isEmpty) continue;
        final ref = '${columnName(c)}${r + 1}';
        data.write(_number.hasMatch(value)
            ? '<c r="$ref"><v>$value</v></c>'
            : '<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${xmlEscape(value)}</t></is></c>');
      }
      data.write('</row>');
    }
    out.xml(
        'xl/worksheets/sheet${s + 1}.xml',
        '$xmlHeader<worksheet $ns><cols>${[for (var c = 0; c < columns; c++) '<col min="${c + 1}" max="${c + 1}" width="${widths[c] + 2}" customWidth="1"/>'].join()}</cols>'
            '<sheetData>$data</sheetData></worksheet>');
  }
  const main = 'spreadsheetml';
  out
    ..contentTypes({
      '/xl/workbook.xml': '$main.sheet.main',
      '/xl/styles.xml': '$main.styles',
      for (var i = 1; i <= names.length; i++)
        '/xl/worksheets/sheet$i.xml': '$main.worksheet',
    })
    ..relationships(
        '_rels/.rels', {'rId1': ('officeDocument', 'xl/workbook.xml')})
    ..xml(
        'xl/workbook.xml',
        '$xmlHeader<workbook $ns xmlns:r="$officeRel"><sheets>'
            '${[for (var i = 0; i < names.length; i++) '<sheet name="${xmlEscape(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
            '</sheets></workbook>')
    ..relationships('xl/_rels/workbook.xml.rels', {
      for (var i = 1; i <= names.length; i++)
        'rId$i': ('worksheet', 'worksheets/sheet$i.xml'),
      'rId${names.length + 1}': ('styles', 'styles.xml'),
    })
    ..xml(
        'xl/styles.xml',
        '$xmlHeader<styleSheet $ns><fonts count="1"><font><sz val="11"/><name val="Arial"/></font></fonts>'
            '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
            '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
            '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
            '<cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>'
            '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>');
  return out.build();
}
