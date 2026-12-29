import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import '../../document/domain/document_source.dart';
import 'office_to_pdf.dart';
import 'ooxml.dart';
import '../../../core/l10n.dart';

const _doc = 'word/document.xml';

class _Run {
  const _Run({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.size = 11,
    this.color = PdfColors.black,
  });

  final bool bold, italic, underline;
  final double size;
  final PdfColor color;

  _Run apply(XmlElement? rPr) {
    if (rPr == null) return this;
    bool toggle(String name, bool now) {
      final e = rPr.child(name);
      if (e == null) return now;
      return !const ['0', 'false', 'none', 'off'].contains(e.attr('w:val'));
    }

    final half = double.tryParse(rPr.child('w:sz')?.attr('w:val') ?? '');
    final hex = rPr.child('w:color')?.attr('w:val');
    return _Run(
      bold: toggle('w:b', bold),
      italic: toggle('w:i', italic),
      underline: toggle('w:u', underline),
      size: half == null ? size : (half / 2).clamp(4, 200).toDouble(),
      color: hex != null && RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)
          ? PdfColor.fromHex(hex)
          : color,
    );
  }

  pw.TextStyle get style => pw.TextStyle(
        fontSize: size,
        color: color,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
        decoration: underline ? pw.TextDecoration.underline : null,
      );
}

/// Paragraph properties after styles have been applied.
class _Para {
  _Run run = const _Run();
  String align = 'left';
  double before = 0, after = 0, indent = 0;
  String? listId;
  int level = 0;
  bool breakBefore = false;

  void apply(XmlElement? pPr) {
    if (pPr == null) return;
    align = pPr.child('w:jc')?.attr('w:val') ?? align;
    final spacing = pPr.child('w:spacing');
    before = _twips(spacing?.attr('w:before')) ?? before;
    after = _twips(spacing?.attr('w:after')) ?? after;
    final ind = pPr.child('w:ind');
    indent = _twips(ind?.attr('w:left') ?? ind?.attr('w:start')) ?? indent;
    final list = pPr.child('w:numPr');
    listId = list?.child('w:numId')?.attr('w:val') ?? listId;
    level = int.tryParse(list?.child('w:ilvl')?.attr('w:val') ?? '') ?? level;
    final b = pPr.child('w:pageBreakBefore');
    if (b != null) breakBefore = b.attr('w:val') != '0';
  }
}

double? _twips(String? v) {
  final n = double.tryParse(v ?? '');
  return n == null ? null : n / 20;
}

class DocxToPdf {
  DocxToPdf(Uint8List file, this._theme)
      : _in = OoxmlReader.open(file, mainPart: _doc);

  final OoxmlReader _in;
  final pw.ThemeData _theme;
  final _styles = <String, XmlElement>{};
  final _levels = <String, Map<int, XmlElement>>{};
  final _counters = <String, List<int>>{};
  late final _links = _in.relations(_doc);
  String? _defaultStyle;
  _Run _base = const _Run();
  double _width = 0, _height = 0;
  int _skipped = 0;

  Future<OfficePdf> convert() async {
    final body = _in.xml(_doc)?.child('w:body');
    if (body == null) throw DocumentException(tr('Berkas Word ini rusak.', 'This Word file is damaged.'));
    _readStyles();
    _readLists();

    final section = body.child('w:sectPr');
    final size = section?.child('w:pgSz');
    final margins = section?.child('w:pgMar');
    double edge(String name) =>
        (_twips(margins?.attr('w:$name'))?.abs() ?? 72).clamp(14, 200).toDouble();
    final format = PdfPageFormat(
      (_twips(size?.attr('w:w')) ?? PdfPageFormat.a4.width).clamp(100, 4000).toDouble(),
      (_twips(size?.attr('w:h')) ?? PdfPageFormat.a4.height).clamp(100, 4000).toDouble(),
      marginLeft: edge('left'),
      marginRight: edge('right'),
      marginTop: edge('top'),
      marginBottom: edge('bottom'),
    );
    _width = format.availableWidth;
    _height = format.availableHeight;

    final content = _blocks(body, inTable: false);
    if (content.isEmpty) content.add(pw.SizedBox(height: 1));
    final pdf = pw.Document(theme: _theme)
      ..addPage(pw.MultiPage(
          pageFormat: format, maxPages: 2000, build: (_) => content));
    try {
      return OfficePdf(await pdf.save(), _skipped);
    } on Object {
      throw DocumentException(
          tr('Tata letak dokumen ini terlalu rumit untuk diubah.', 'The layout of this document is too complex to convert.'));
    }
  }

  void _readStyles() {
    final root = _in.xml('word/styles.xml');
    if (root == null) return;
    _base = _base.apply(
        root.at(['w:docDefaults', 'w:rPrDefault', 'w:rPr']));
    for (final s in root.all('w:style')) {
      final id = s.attr('w:styleId');
      if (id == null) continue;
      _styles[id] = s;
      if (s.attr('w:type') == 'paragraph' && s.attr('w:default') == '1') {
        _defaultStyle = id;
      }
    }
    _defaults = root.at(['w:docDefaults', 'w:pPrDefault', 'w:pPr']);
  }

  XmlElement? _defaults;

  /// The style and everything it is based on, most general first.
  List<XmlElement> _chain(String? id) {
    final chain = <XmlElement>[];
    var next = id;
    while (next != null && chain.length < 20) {
      final style = _styles[next];
      if (style == null) break;
      chain.insert(0, style);
      next = style.child('w:basedOn')?.attr('w:val');
    }
    return chain;
  }

  void _readLists() {
    final root = _in.xml('word/numbering.xml');
    if (root == null) return;
    final shapes = {
      for (final a in root.all('w:abstractNum'))
        a.attr('w:abstractNumId'): {
          for (final l in a.all('w:lvl'))
            int.tryParse(l.attr('w:ilvl') ?? '') ?? 0: l,
        },
    };
    for (final n in root.all('w:num')) {
      final id = n.attr('w:numId');
      final shape = shapes[n.child('w:abstractNumId')?.attr('w:val')];
      if (id != null && shape != null) _levels[id] = shape;
    }
  }

  List<pw.Widget> _blocks(XmlElement parent, {required bool inTable}) => [
        for (final e in parent.childElements)
          ...switch (e.name.qualified) {
            'w:p' => _paragraph(e, inTable: inTable),
            'w:tbl' => [_table(e), pw.SizedBox(height: 6)],
            'w:sdt' => e.child('w:sdtContent') == null
                ? const <pw.Widget>[]
                : _blocks(e.child('w:sdtContent')!, inTable: inTable),
            _ => const <pw.Widget>[],
          },
      ];

  List<pw.Widget> _paragraph(XmlElement p, {required bool inTable}) {
    final pPr = p.child('w:pPr');
    final para = _Para()
      ..run = _base
      ..apply(_defaults);
    for (final s in _chain(pPr?.at(['w:pStyle'])?.attr('w:val') ?? _defaultStyle)) {
      para
        ..apply(s.child('w:pPr'))
        ..run = para.run.apply(s.child('w:rPr'));
    }
    para.apply(pPr);

    final out = <pw.Widget>[];
    var spans = <pw.InlineSpan>[];
    final prefix = _marker(para);
    if (prefix != null) spans.add(pw.TextSpan(text: prefix, style: para.run.style));

    void flush({bool last = false}) {
      if (spans.isEmpty) return;
      out.add(pw.Padding(
        padding: pw.EdgeInsets.only(
          left: math.min(para.indent, _width * .5),
          top: out.isEmpty ? para.before.clamp(0, 60).toDouble() : 0,
          bottom: last ? para.after.clamp(0, 60).toDouble() : 0,
        ),
        child: pw.RichText(
          text: pw.TextSpan(children: spans),
          textAlign: switch (para.align) {
            'center' => pw.TextAlign.center,
            'right' || 'end' => pw.TextAlign.right,
            'both' || 'distribute' => pw.TextAlign.justify,
            _ => pw.TextAlign.left,
          },
          // Lets a long paragraph continue on the next page.
          overflow: inTable ? pw.TextOverflow.visible : pw.TextOverflow.span,
        ),
      ));
      spans = [];
    }

    void add(XmlElement run) {
      var style = para.run;
      final rPr = run.child('w:rPr');
      for (final s in _chain(rPr?.child('w:rStyle')?.attr('w:val'))) {
        style = style.apply(s.child('w:rPr'));
      }
      style = style.apply(rPr);
      if (rPr?.child('w:vanish') != null) return;
      final text = StringBuffer();
      void end() {
        if (text.isEmpty) return;
        spans.add(pw.TextSpan(text: text.toString(), style: style.style));
        text.clear();
      }

      for (final e in run.childElements) {
        switch (e.name.qualified) {
          case 'w:t':
            text.write(e.innerText);
          case 'w:tab':
            text.write('    ');
          case 'w:noBreakHyphen':
            text.write('-');
          case 'w:br' when e.attr('w:type') == 'page' && !inTable:
            end();
            flush();
            out.add(pw.NewPage());
          case 'w:br' || 'w:cr':
            text.write('\n');
          case 'w:drawing' || 'w:pict' || 'w:object' || 'mc:AlternateContent':
            end();
            flush();
            final picture = _picture(e);
            if (picture == null) {
              _skipped++;
            } else {
              out.add(pw.Align(
                  alignment: para.align == 'center'
                      ? pw.Alignment.center
                      : pw.Alignment.centerLeft,
                  child: picture));
            }
        }
      }
      end();
    }

    void walk(XmlElement parent) {
      for (final e in parent.childElements) {
        switch (e.name.qualified) {
          case 'w:r':
            add(e);
          // Text removed with tracked changes stays out.
          case 'w:hyperlink' || 'w:ins' || 'w:smartTag' || 'w:fldSimple':
            walk(e);
          case 'w:sdt':
            final inner = e.child('w:sdtContent');
            if (inner != null) walk(inner);
        }
      }
    }

    walk(p);
    flush(last: true);
    if (out.isEmpty) out.add(pw.SizedBox(height: para.run.size * 1.2));
    if (para.breakBefore && !inTable) out.insert(0, pw.NewPage());
    return out;
  }

  String? _marker(_Para para) {
    final id = para.listId;
    if (id == null || id == '0') return null;
    final level = _levels[id]?[para.level];
    if (level == null) return null;
    para.indent = math.max(para.indent,
        _twips(level.at(['w:pPr', 'w:ind'])?.attr('w:left')) ?? 18);
    final format = level.child('w:numFmt')?.attr('w:val') ?? 'decimal';
    if (format == 'none') return null;
    if (format == 'bullet') return '•  ';

    final counts = _counters.putIfAbsent(id, () => List.filled(10, 0));
    counts[para.level]++;
    counts.fillRange(para.level + 1, 10, 0);
    final pattern = level.child('w:lvlText')?.attr('w:val') ?? '%1.';
    final text = pattern.replaceAllMapped(RegExp(r'%(\d)'), (m) {
      final l = int.parse(m[1]!) - 1;
      final shape = _levels[id]?[l];
      final start =
          int.tryParse(shape?.child('w:start')?.attr('w:val') ?? '') ?? 1;
      return formatCounter(math.max(counts[l], 1) + start - 1,
          shape?.child('w:numFmt')?.attr('w:val') ?? 'decimal');
    });
    return '$text  ';
  }

  pw.Widget? _picture(XmlElement e) {
    final id = e.deep('a:blip').firstOrNull?.attr('r:embed');
    final part = _links[id]?.$2;
    final image = decodeOfficeImage(part == null ? null : _in.bytes(part));
    if (image == null) return null;
    final extent = e.deep('wp:extent').firstOrNull;
    final w = (double.tryParse(extent?.attr('cx') ?? '') ?? 2540000) / 12700;
    final h = (double.tryParse(extent?.attr('cy') ?? '') ?? 2540000) / 12700;
    final f = [1.0, _width / w, _height * .95 / h].reduce(math.min);
    return pw.Image(image, width: w * f, height: h * f, fit: pw.BoxFit.fill);
  }

  pw.Widget _table(XmlElement t) {
    final grid = [
      for (final g in t.child('w:tblGrid')?.all('w:gridCol') ??
          const <XmlElement>[])
        math.max(_twips(g.attr('w:w')) ?? 0, 6.0),
    ];
    final rows = <List<pw.Widget>>[];
    for (final r in t.all('w:tr')) {
      final cells = <pw.Widget>[];
      for (final c in r.all('w:tc')) {
        final tcPr = c.child('w:tcPr');
        final merged = tcPr?.child('w:vMerge');
        final hidden = merged != null && merged.attr('w:val') != 'restart';
        cells.add(pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: hidden ? const [] : _blocks(c, inTable: true),
          ),
        ));
        final span =
            int.tryParse(tcPr?.child('w:gridSpan')?.attr('w:val') ?? '') ?? 1;
        for (var i = 1; i < span.clamp(1, 60); i++) {
          cells.add(pw.SizedBox());
        }
      }
      if (cells.isNotEmpty) rows.add(cells);
    }
    if (rows.isEmpty) return pw.SizedBox();
    final columns = rows.map((r) => r.length).reduce(math.max);
    return pw.Table(
      border: pw.TableBorder.all(width: .5, color: PdfColors.grey600),
      columnWidths: {
        for (var i = 0; i < columns; i++)
          i: pw.FlexColumnWidth(i < grid.length ? grid[i] : 60),
      },
      children: [
        for (final r in rows)
          pw.TableRow(children: [
            ...r,
            for (var i = r.length; i < columns; i++) pw.SizedBox(),
          ]),
      ],
    );
  }
}

/// JPEG or PNG; other formats, such as EMF, cannot be drawn.
pw.ImageProvider? decodeOfficeImage(Uint8List? bytes) {
  if (bytes == null || bytes.length < 8) return null;
  final jpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
  final png = bytes[0] == 0x89 && bytes[1] == 0x50;
  if (!jpeg && !png) return null;
  try {
    return pw.MemoryImage(bytes);
  } on Object {
    return null;
  }
}

String formatCounter(int n, String format) {
  String letters() {
    var v = n, s = '';
    while (v > 0) {
      v--;
      s = String.fromCharCode(97 + v % 26) + s;
      v ~/= 26;
    }
    return s;
  }

  String roman() {
    const parts = {
      1000: 'm', 900: 'cm', 500: 'd', 400: 'cd', 100: 'c', 90: 'xc', //
      50: 'l', 40: 'xl', 10: 'x', 9: 'ix', 5: 'v', 4: 'iv', 1: 'i',
    };
    var v = n, s = '';
    parts.forEach((value, mark) {
      while (v >= value) {
        s += mark;
        v -= value;
      }
    });
    return s;
  }

  return switch (format) {
    'lowerLetter' => letters(),
    'upperLetter' => letters().toUpperCase(),
    'lowerRoman' => roman(),
    'upperRoman' => roman().toUpperCase(),
    _ => '$n',
  };
}
