import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import '../../document/domain/document_source.dart';
import 'office_to_pdf.dart';
import 'ooxml.dart';
import '../../../core/l10n.dart';

const _book = 'xl/workbook.xml';

class _Cell {
  const _Cell(this.text, {this.isNumber = false, this.bold = false});
  final String text;
  final bool isNumber, bold;
}

class XlsxToPdf {
  XlsxToPdf(Uint8List file, this._theme)
      : _in = OoxmlReader.open(file, mainPart: _book);

  static const _maxRows = 10000;
  final OoxmlReader _in;
  final pw.ThemeData _theme;
  final _strings = <String>[];
  final _formats = <String>[];
  final _bold = <bool>[];
  bool _from1904 = false;
  int _skipped = 0;

  Future<OfficePdf> convert() async {
    final book = _in.xml(_book)!;
    _from1904 =
        const ['1', 'true'].contains(book.child('workbookPr')?.attr('date1904'));
    _readStrings();
    _readStyles();
    final links = _in.relations(_book);
    final pdf = pw.Document(theme: _theme);
    var pages = 0, total = 0;
    for (final s
        in book.child('sheets')?.all('sheet') ?? const <XmlElement>[]) {
      if ((s.attr('state') ?? 'visible') != 'visible') continue;
      final part = links[s.attr('r:id')]?.$2;
      final root = part == null ? null : _in.xml(part);
      if (root == null) continue;
      if (root.child('drawing') != null) _skipped++;
      final rows = _rows(root);
      if (rows.isEmpty) continue;
      total += rows.length;
      if (total > _maxRows) {
        throw DocumentException(
            tr('Buku kerja ini melebihi 10.000 baris. Bagi dulu menjadi beberapa '
            'berkas.', 'This workbook has more than 10,000 rows. Split it into several files first.'));
      }
      _addSheet(pdf, s.attr('name') ?? '', rows);
      pages++;
    }
    if (pages == 0) {
      throw DocumentException(tr('Berkas Excel ini tidak berisi data.', 'This Excel file has no data.'));
    }
    try {
      return OfficePdf(await pdf.save(), _skipped);
    } on Object {
      throw DocumentException(tr('Ada sel yang terlalu panjang untuk satu halaman.', 'One of the cells is too long for a page.'));
    }
  }

  void _readStrings() {
    final root = _in.xml('xl/sharedStrings.xml');
    if (root == null) return;
    for (final si in root.all('si')) {
      _strings.add(_text(si));
    }
  }

  /// Plain or rich text, without phonetic hints.
  static String _text(XmlElement e) => [
        ...e.all('t'),
        for (final r in e.all('r')) ...r.all('t'),
      ].map((t) => t.innerText).join();

  void _readStyles() {
    final root = _in.xml('xl/styles.xml');
    if (root == null) return;
    final custom = {
      for (final f
          in root.child('numFmts')?.all('numFmt') ?? const <XmlElement>[])
        f.attr('numFmtId'): f.attr('formatCode') ?? '',
    };
    final fonts = [
      for (final f in root.child('fonts')?.all('font') ?? const <XmlElement>[])
        f.child('b') != null && f.child('b')!.attr('val') != '0',
    ];
    const builtIn = {
      '1': '0', '2': '0.00', '3': '#,##0', '4': '#,##0.00', '9': '0%', //
      '10': '0.00%', '14': 'dd/mm/yyyy', '15': 'dd/mm/yyyy',
      '16': 'dd/mm/yyyy', '17': 'dd/mm/yyyy', '18': 'hh:mm', '19': 'hh:mm:ss',
      '20': 'hh:mm', '21': 'hh:mm:ss', '22': 'dd/mm/yyyy hh:mm',
      '37': '#,##0', '38': '#,##0', '39': '#,##0.00', '40': '#,##0.00',
      '41': '#,##0', '42': '#,##0', '43': '#,##0.00', '44': '#,##0.00',
    };
    for (final xf
        in root.child('cellXfs')?.all('xf') ?? const <XmlElement>[]) {
      final id = xf.attr('numFmtId');
      _formats.add(custom[id] ?? builtIn[id] ?? '');
      final font = int.tryParse(xf.attr('fontId') ?? '') ?? -1;
      _bold.add(font >= 0 && font < fonts.length && fonts[font]);
    }
  }

  List<List<_Cell?>> _rows(XmlElement root) {
    final out = <List<_Cell?>>[];
    var expected = 0;
    for (final r in root.child('sheetData')?.all('row') ?? const <XmlElement>[]) {
      final index = (int.tryParse(r.attr('r') ?? '') ?? expected + 1) - 1;
      final cells = <_Cell?>[];
      for (final c in r.all('c')) {
        final column = _column(c.attr('r')) ?? cells.length;
        if (column > 500) break;
        while (cells.length < column) {
          cells.add(null);
        }
        cells.add(_cell(c));
      }
      while (cells.isNotEmpty && (cells.last?.text ?? '').isEmpty) {
        cells.removeLast();
      }
      if (cells.isEmpty) continue;
      // Keep a visible gap, but not hundreds of blank rows.
      for (var i = expected; i < index && i < expected + 2 && out.isNotEmpty; i++) {
        out.add(const []);
      }
      out.add(cells);
      expected = index + 1;
    }
    return out;
  }

  static int? _column(String? ref) {
    final letters = RegExp(r'^[A-Z]+').stringMatch(ref ?? '');
    if (letters == null) return null;
    return letters.codeUnits.fold(0, (n, c) => n * 26 + c - 64) - 1;
  }

  _Cell _cell(XmlElement c) {
    final style = int.tryParse(c.attr('s') ?? '') ?? 0;
    final bold = style < _bold.length && _bold[style];
    final value = c.child('v')?.innerText ?? '';
    switch (c.attr('t')) {
      case 's':
        final i = int.tryParse(value) ?? -1;
        return _Cell(i >= 0 && i < _strings.length ? _strings[i] : '',
            bold: bold);
      case 'inlineStr':
        final s = c.child('is');
        return _Cell(s == null ? '' : _text(s), bold: bold);
      case 'b':
        return _Cell(value == '1' ? 'BENAR' : 'SALAH', bold: bold);
      case 'str' || 'e':
        return _Cell(value, bold: bold);
    }
    final number = double.tryParse(value);
    if (number == null) return _Cell(value, bold: bold);
    return _Cell(
        formatCell(number, style < _formats.length ? _formats[style] : '',
            from1904: _from1904),
        isNumber: true,
        bold: bold);
  }

  void _addSheet(pw.Document pdf, String name, List<List<_Cell?>> rows) {
    final columns = rows.map((r) => r.length).fold(1, math.max);
    final widths = [
      for (var c = 0; c < columns; c++)
        rows
                .map((r) => c < r.length ? (r[c]?.text.length ?? 0) : 0)
                .fold(3, math.max)
                .clamp(3, 45) *
            4.6 +
        8,
    ];
    final sum = widths.fold(0.0, (a, b) => a + b);
    final format = (sum > PdfPageFormat.a4.width - 56
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4)
        .copyWith(marginLeft: 28, marginRight: 28, marginTop: 32, marginBottom: 32);
    final room = format.availableWidth;

    // Text may shrink to 65%; beyond that the columns continue on new pages.
    final groups = <List<int>>[];
    var used = double.infinity;
    for (var c = 0; c < columns; c++) {
      if (used + widths[c] > room / .65) {
        groups.add([]);
        used = 0;
      }
      groups.last.add(c);
      used += widths[c];
    }
    for (final group in groups) {
      final width = group.fold(0.0, (a, c) => a + widths[c]);
      final scale = math.min(1.0, room / width);
      pdf.addPage(pw.MultiPage(
        pageFormat: format,
        maxPages: 2000,
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Text(name,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        ),
        build: (_) => [
          pw.Table(
            border: pw.TableBorder.all(width: .4, color: PdfColors.grey500),
            tableWidth: pw.TableWidth.min,
            columnWidths: {
              for (var i = 0; i < group.length; i++)
                i: pw.FixedColumnWidth(widths[group[i]] * scale),
            },
            children: [
              for (final row in rows)
                pw.TableRow(children: [
                  for (final c in group) _draw(c < row.length ? row[c] : null, scale),
                ]),
            ],
          ),
        ],
      ));
    }
  }

  pw.Widget _draw(_Cell? cell, double scale) => pw.Padding(
        padding: pw.EdgeInsets.symmetric(horizontal: 3 * scale, vertical: 2),
        child: pw.Text(
          cell?.text ?? '',
          textAlign:
              cell?.isNumber ?? false ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: 8 * scale,
            fontWeight:
                cell?.bold ?? false ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );
}

/// Covers dates, times, percentages, decimals and thousands. Numbers are
/// written the Indonesian way: 1.500,25.
String formatCell(double value, String code, {bool from1904 = false}) {
  final format = code
      .split(';')
      .first
      .replaceAll(RegExp(r'"[^"]*"|\\.|\[[^\]]*\]|_.|\*.'), '');
  final lower = format.toLowerCase();
  final hasDate = lower.contains(RegExp('[dy]')) ||
      (lower.contains('m') && !lower.contains(RegExp('[hs]')));
  final hasTime = lower.contains(RegExp('[hs]'));
  if ((hasDate || hasTime) && !lower.contains('general')) {
    final minutes = (value * 24 * 3600).round();
    final t = DateTime.utc(from1904 ? 1904 : 1899, from1904 ? 1 : 12,
            from1904 ? 1 : 30)
        .add(Duration(seconds: minutes));
    String two(int n) => n.toString().padLeft(2, '0');
    return [
      if (hasDate) '${two(t.day)}/${two(t.month)}/${t.year}',
      if (hasTime)
        '${two(t.hour)}:${two(t.minute)}${lower.contains('s') ? ':${two(t.second)}' : ''}',
    ].join(' ');
  }
  final percent = format.contains('%');
  final n = percent ? value * 100 : value;
  final decimals = RegExp(r'\.([0#?]+)').firstMatch(format)?[1]?.length;
  String digits;
  if (decimals != null || RegExp('[0#]').hasMatch(format)) {
    digits = n.toStringAsFixed((decimals ?? 0).clamp(0, 10));
  } else if (n == n.roundToDouble() && n.abs() < 1e15) {
    digits = n.toStringAsFixed(0);
  } else {
    digits = double.parse(n.toStringAsPrecision(12)).toString();
  }
  final parts = digits.split('.');
  if (format.contains(',')) {
    parts[0] = parts[0].replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  }
  return parts.join(',') + (percent ? '%' : '');
}
