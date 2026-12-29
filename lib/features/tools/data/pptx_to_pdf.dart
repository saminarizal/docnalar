import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import '../../document/domain/document_source.dart';
import 'docx_to_pdf.dart' show decodeOfficeImage, formatCounter;
import 'office_to_pdf.dart';
import 'ooxml.dart';
import '../../../core/l10n.dart';

const _show = 'ppt/presentation.xml';

/// Position on the slide in points.
class _Box {
  const _Box(this.x, this.y, this.w, this.h);
  final double x, y, w, h;
}

typedef _Place = _Box Function(_Box);

class PptxToPdf {
  PptxToPdf(Uint8List file, this._theme)
      : _in = OoxmlReader.open(file, mainPart: _show);

  final OoxmlReader _in;
  final pw.ThemeData _theme;
  final _colors = <String, PdfColor>{};
  XmlElement? _layout, _master;
  int _skipped = 0;

  Future<OfficePdf> convert() async {
    final show = _in.xml(_show)!;
    final links = _in.relations(_show);
    final size = show.child('p:sldSz');
    final width = _pt(size?.attr('cx')) ?? 960;
    final height = _pt(size?.attr('cy')) ?? 540;
    final format = PdfPageFormat(
        width.clamp(50, 5000).toDouble(), height.clamp(50, 5000).toDouble());

    final pdf = pw.Document(theme: _theme);
    var count = 0;
    for (final id
        in show.child('p:sldIdLst')?.all('p:sldId') ?? const <XmlElement>[]) {
      final part = links[id.attr('r:id')]?.$2;
      final slide = part == null ? null : _in.xml(part);
      if (part == null || slide == null || slide.attr('show') == '0') continue;
      final layoutPart = _in.related(part, 'slideLayout');
      final masterPart =
          layoutPart == null ? null : _in.related(layoutPart, 'slideMaster');
      _layout = layoutPart == null ? null : _in.xml(layoutPart);
      _master = masterPart == null ? null : _in.xml(masterPart);
      _readColors(masterPart);

      final widgets = <pw.Widget>[
        // Logos and shapes of the template, without its sample text.
        if (masterPart != null && _layout?.attr('showMasterSp') != '0')
          ..._tree(_master, masterPart, template: true),
        if (layoutPart != null && slide.attr('showMasterSp') != '0')
          ..._tree(_layout, layoutPart, template: true),
        ..._tree(slide, part),
      ];
      final background = _background(slide) ??
          _background(_layout) ??
          _background(_master) ??
          PdfColors.white;
      pdf.addPage(pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Container(
          width: format.width,
          height: format.height,
          color: background,
          child: pw.Stack(children: widgets),
        ),
      ));
      count++;
    }
    if (count == 0) {
      throw DocumentException(tr('Presentasi ini tidak memiliki slide.', 'This presentation has no slides.'));
    }
    return OfficePdf(await pdf.save(), _skipped);
  }

  static double? _pt(String? emu) {
    final n = double.tryParse(emu ?? '');
    return n == null ? null : n / 12700;
  }

  void _readColors(String? masterPart) {
    _colors
      ..clear()
      ..addAll({'dk1': PdfColors.black, 'lt1': PdfColors.white});
    if (masterPart == null) return;
    final theme = _in.related(masterPart, 'theme');
    final scheme = theme == null
        ? null
        : _in.xml(theme)?.at(['a:themeElements', 'a:clrScheme']);
    for (final e in scheme?.childElements ?? const <XmlElement>[]) {
      final c = e.childElements.firstOrNull;
      final hex = c?.attr('lastClr') ?? c?.attr('val') ?? '';
      if (RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)) {
        _colors[e.name.local] = PdfColor.fromHex(hex);
      }
    }
    final map = _master?.child('p:clrMap');
    for (final a in map?.attributes ?? const <XmlAttribute>[]) {
      final c = _colors[a.value];
      if (c != null) _colors[a.name.local] = c;
    }
  }

  /// Colour of the first colour element inside [parent].
  PdfColor? _color(XmlElement? parent) {
    final e = parent?.childElements.firstOrNull;
    if (e == null) return null;
    final value = e.attr('val') ?? '';
    final base = switch (e.name.qualified) {
      'a:srgbClr' when value.length == 6 => PdfColor.fromHex(value),
      'a:sysClr' when e.attr('lastClr')?.length == 6 =>
        PdfColor.fromHex(e.attr('lastClr')!),
      'a:schemeClr' => _colors[value],
      _ => null,
    };
    if (base == null) return null;
    double part(String name, double other) =>
        (double.tryParse(e.child(name)?.attr('val') ?? '') ?? other * 100000) /
        100000;
    final mod = part('a:lumMod', 1), off = part('a:lumOff', 0);
    if (mod == 1 && off == 0) return base;
    final hsl = base.toHsl();
    return PdfColorHsl(hsl.hue, hsl.saturation,
            (hsl.lightness * mod + off).clamp(0, 1).toDouble());
  }

  PdfColor? _background(XmlElement? root) {
    final bg = root?.at(['p:cSld', 'p:bg']);
    return _color(bg?.at(['p:bgPr', 'a:solidFill'])) ??
        _color(bg?.child('p:bgRef'));
  }

  List<pw.Widget> _tree(XmlElement? root, String part, {bool template = false}) {
    final tree = root?.at(['p:cSld', 'p:spTree']);
    if (tree == null) return const [];
    return _shapes(tree, _in.relations(part), (b) => b, template);
  }

  List<pw.Widget> _shapes(XmlElement tree, Map<String, (String, String)> links,
      _Place place, bool template) {
    final out = <pw.Widget>[];
    for (final e in tree.childElements) {
      switch (e.name.qualified) {
        case 'p:sp' || 'p:cxnSp':
          if (template && _placeholder(e) != null) continue;
          final w = _shape(e, place);
          if (w != null) out.add(w);
        case 'p:pic':
          final box = _frame(e.at(['p:spPr', 'a:xfrm']));
          final id = e.at(['p:blipFill', 'a:blip'])?.attr('r:embed');
          final target = links[id]?.$2;
          final image =
              decodeOfficeImage(target == null ? null : _in.bytes(target));
          if (image == null || box == null) {
            _skipped++;
          } else {
            out.add(_at(place(box), pw.Image(image, fit: pw.BoxFit.fill)));
          }
        case 'p:graphicFrame':
          final table = e.deep('a:tbl').firstOrNull;
          final box = _frame(e.child('p:xfrm'));
          if (table == null || box == null) {
            _skipped++;
          } else {
            out.add(_at(place(box), _table(table), grow: true));
          }
        case 'p:grpSp':
          out.addAll(_shapes(e, links, _groupPlace(e, place), template));
      }
    }
    return out;
  }

  /// Groups have their own coordinates, mapped onto the slide.
  _Place _groupPlace(XmlElement g, _Place outer) {
    final x = g.at(['p:grpSpPr', 'a:xfrm']);
    final box = _frame(x);
    final cx = _pt(x?.child('a:chOff')?.attr('x')) ?? 0;
    final cy = _pt(x?.child('a:chOff')?.attr('y')) ?? 0;
    final cw = _pt(x?.child('a:chExt')?.attr('cx')) ?? 0;
    final ch = _pt(x?.child('a:chExt')?.attr('cy')) ?? 0;
    if (box == null || cw == 0 || ch == 0) return outer;
    final fx = box.w / cw, fy = box.h / ch;
    return (b) => outer(_Box(box.x + (b.x - cx) * fx, box.y + (b.y - cy) * fy,
        b.w * fx, b.h * fy));
  }

  static _Box? _frame(XmlElement? xfrm) {
    final x = _pt(xfrm?.child('a:off')?.attr('x'));
    final y = _pt(xfrm?.child('a:off')?.attr('y'));
    final w = _pt(xfrm?.child('a:ext')?.attr('cx'));
    final h = _pt(xfrm?.child('a:ext')?.attr('cy'));
    if (x == null || y == null || w == null || h == null) return null;
    return _Box(x, y, w, h);
  }

  pw.Widget _at(_Box b, pw.Widget child, {bool grow = false}) => pw.Positioned(
        left: b.x,
        top: b.y,
        child: grow
            ? pw.SizedBox(width: b.w, child: child)
            : pw.SizedBox(width: b.w, height: b.h, child: child),
      );

  static XmlElement? _placeholder(XmlElement sp) =>
      sp.at(['p:nvSpPr', 'p:nvPr', 'p:ph']);

  /// The matching placeholder in the layout or master.
  XmlElement? _inherited(XmlElement? root, XmlElement ph) {
    final type = ph.attr('type') ?? 'body', index = ph.attr('idx');
    XmlElement? byType;
    for (final sp in root?.at(['p:cSld', 'p:spTree'])?.all('p:sp') ??
        const <XmlElement>[]) {
      final other = _placeholder(sp);
      if (other == null) continue;
      if (index != null && other.attr('idx') == index) return sp;
      final t = other.attr('type') ?? 'body';
      if (t == type || (t == 'title' && type == 'ctrTitle')) byType ??= sp;
    }
    return byType;
  }

  pw.Widget? _shape(XmlElement sp, _Place place) {
    final ph = _placeholder(sp);
    final parents = [
      if (ph != null) ...[
        ?_inherited(_layout, ph),
        ?_inherited(_master, ph),
      ],
    ];
    final spPr = sp.child('p:spPr');
    final frame = [spPr, ...parents.map((p) => p.child('p:spPr'))]
        .map((p) => _frame(p?.child('a:xfrm')))
        .nonNulls
        .firstOrNull;
    if (frame == null) return null;
    final box = place(frame);

    final fill = _color(spPr?.child('a:solidFill')) ??
        (spPr?.child('a:noFill') == null
            ? _color(sp.at(['p:style', 'a:fillRef']))
            : null);
    final line = spPr?.child('a:ln');
    final stroke = line?.child('a:noFill') != null
        ? null
        : _color(line?.child('a:solidFill'));
    if (sp.name.qualified == 'p:cxnSp') {
      final c = stroke ?? _color(sp.at(['p:style', 'a:lnRef']));
      return _at(
          _Box(box.x, box.y, math.max(box.w, 1), math.max(box.h, 1)),
          box.w > 2 && box.h > 2
              ? pw.SizedBox() // Slanted connectors are not drawn
              : pw.Container(color: c ?? PdfColors.grey700));
    }

    final body = sp.child('p:txBody');
    final text = body == null
        ? null
        : _text(body, ph, parents, sp.at(['p:style', 'a:fontRef']));
    if (fill == null && stroke == null && text == null) return null;

    final anchors = [body, ...parents.map((p) => p.child('p:txBody'))]
        .map((b) => b?.child('a:bodyPr')?.attr('anchor'))
        .nonNulls;
    final round = spPr?.child('a:prstGeom')?.attr('prst');
    return _at(
      box,
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        alignment: switch (anchors.firstOrNull) {
          'ctr' => pw.Alignment.centerLeft,
          'b' => pw.Alignment.bottomLeft,
          _ => pw.Alignment.topLeft,
        },
        decoration: pw.BoxDecoration(
          color: fill,
          border: stroke == null ? null : pw.Border.all(color: stroke),
          borderRadius: switch (round) {
            'ellipse' => pw.BorderRadius.circular(math.min(box.w, box.h) / 2),
            'roundRect' =>
              pw.BorderRadius.circular(math.min(box.w, box.h) / 6),
            _ => null,
          },
        ),
        child: text == null
            ? null
            : pw.FittedBox(
                // Shrinks text that is longer than its box.
                fit: pw.BoxFit.scaleDown,
                alignment: pw.Alignment.topLeft,
                child: pw.SizedBox(
                    width: math.max(box.w - 14, 1), child: text),
              ),
      ),
    );
  }

  pw.Widget? _text(XmlElement body, XmlElement? ph, List<XmlElement> parents,
      XmlElement? fontRef) {
    final kind = ph?.attr('type') ?? (ph == null ? 'other' : 'body');
    final title = kind == 'title' || kind == 'ctrTitle';
    final defaults = _master?.at([
      'p:txStyles',
      title
          ? 'p:titleStyle'
          : ph == null
              ? 'p:otherStyle'
              : 'p:bodyStyle',
    ]);
    final counters = <int, int>{};
    final paragraphs = <pw.Widget>[];
    for (final p in body.all('a:p')) {
      final pPr = p.child('a:pPr');
      final level = int.tryParse(pPr?.attr('lvl') ?? '') ?? 0;
      // Nearest first: paragraph, shape, layout, master.
      final levels = [
        ?pPr,
        ?body.at(['a:lstStyle', 'a:lvl${level + 1}pPr']),
        for (final parent in parents)
          ?parent.at(['p:txBody', 'a:lstStyle', 'a:lvl${level + 1}pPr']),
        ?defaults?.child('a:lvl${level + 1}pPr'),
      ];
      String? inherited(String name) =>
          levels.map((l) => l.child('a:defRPr')?.attr(name)).nonNulls.firstOrNull;
      final baseSize = (double.tryParse(inherited('sz') ?? '') ??
              (title ? 4400 : 1800)) /
          100;
      final baseColor = levels
              .map((l) => _color(l.at(['a:defRPr', 'a:solidFill'])))
              .nonNulls
              .firstOrNull ??
          _color(fontRef) ??
          _colors['tx1'] ??
          PdfColors.black;

      final spans = <pw.InlineSpan>[];
      var size = baseSize;
      for (final r in p.childElements) {
        final name = r.name.qualified;
        if (name == 'a:br') spans.add(const pw.TextSpan(text: '\n'));
        if (name != 'a:r' && name != 'a:fld') continue;
        final rPr = r.child('a:rPr');
        size = (double.tryParse(rPr?.attr('sz') ?? '') ?? baseSize * 100) / 100;
        bool on(String key) =>
            const ['1', 'true'].contains(rPr?.attr(key) ?? inherited(key));
        spans.add(pw.TextSpan(
          text: (r.child('a:t')?.innerText ?? '').replaceAll('\t', '    '),
          style: pw.TextStyle(
            fontSize: size.clamp(1, 400).toDouble(),
            color: _color(rPr?.child('a:solidFill')) ?? baseColor,
            fontWeight: on('b') ? pw.FontWeight.bold : pw.FontWeight.normal,
            fontStyle: on('i') ? pw.FontStyle.italic : pw.FontStyle.normal,
            decoration: (rPr?.attr('u') ?? 'none') == 'none'
                ? null
                : pw.TextDecoration.underline,
          ),
        ));
      }
      if (spans.isEmpty) {
        paragraphs.add(pw.SizedBox(height: baseSize * 1.2));
        continue;
      }

      String? marker;
      for (final l in levels) {
        if (l.child('a:buNone') != null) break;
        final auto = l.child('a:buAutoNum');
        if (auto != null) {
          final n = counters[level] = (counters[level] ?? 0) + 1;
          final type = auto.attr('type') ?? '';
          final format = type.startsWith('alphaLc')
              ? 'lowerLetter'
              : type.startsWith('alphaUc')
                  ? 'upperLetter'
                  : type.startsWith('romanLc')
                      ? 'lowerRoman'
                      : type.startsWith('romanUc')
                          ? 'upperRoman'
                          : 'decimal';
          marker = '${formatCounter(n, format)}.  ';
          break;
        }
        if (l.child('a:buChar') != null) {
          marker = '•  ';
          break;
        }
      }
      final align =
          levels.map((l) => l.attr('algn')).nonNulls.firstOrNull;
      paragraphs.add(pw.Padding(
        padding: pw.EdgeInsets.only(left: level * 18, bottom: baseSize * .2),
        child: pw.RichText(
          text: pw.TextSpan(children: [
            if (marker != null)
              pw.TextSpan(
                  text: marker,
                  style: pw.TextStyle(fontSize: size, color: baseColor)),
            ...spans,
          ]),
          textAlign: switch (align) {
            'ctr' => pw.TextAlign.center,
            'r' => pw.TextAlign.right,
            'just' => pw.TextAlign.justify,
            _ => pw.TextAlign.left,
          },
        ),
      ));
    }
    if (!body.deep('a:t').any((t) => t.innerText.trim().isNotEmpty)) return null;
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: paragraphs,
    );
  }

  pw.Widget _table(XmlElement t) {
    final widths = [
      for (final g
          in t.child('a:tblGrid')?.all('a:gridCol') ?? const <XmlElement>[])
        math.max(_pt(g.attr('w')) ?? 0, 4.0),
    ];
    final columns = math.max(widths.length, 1);
    return pw.Table(
      border: pw.TableBorder.all(width: .75, color: PdfColors.grey500),
      columnWidths: {
        for (var i = 0; i < widths.length; i++)
          i: pw.FlexColumnWidth(widths[i]),
      },
      children: [
        for (final r in t.all('a:tr'))
          pw.TableRow(children: () {
            final cells = [
              for (final c in r.all('a:tc').take(columns))
                pw.Container(
                  color: _color(c.at(['a:tcPr', 'a:solidFill'])),
                  padding: const pw.EdgeInsets.all(4),
                  child: c.child('a:txBody') == null
                      ? null
                      : _text(c.child('a:txBody')!, null, const [], null),
                ),
            ];
            while (cells.length < columns) {
              cells.add(pw.Container());
            }
            return cells;
          }()),
      ],
    );
  }
}
