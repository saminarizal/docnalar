import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../../core/l10n.dart';
import '../domain/text_layout.dart';
import 'font_fit.dart';
import 'ooxml.dart';
import 'pdf_page_reader.dart' show PageArt;

/// A page of the Word file.
class DocxPage {
  /// Paragraphs that flow, with the artwork of the page behind them.
  const DocxPage.text(this.width, this.height, PageLayout this.layout, {this.art})
      : jpeg = null,
        boxes = null;

  /// Text boxes in their exact place, on top of the artwork.
  const DocxPage.placed(this.width, this.height, List<TextBlock> this.boxes, {this.art})
      : jpeg = null,
        layout = null;

  /// A scan.
  const DocxPage.picture(this.width, this.height, Uint8List this.jpeg)
      : layout = null,
        boxes = null,
        art = null;

  /// Page size in points.
  final double width, height;
  final PageLayout? layout;
  final List<TextBlock>? boxes;
  final PageArt? art;
  final Uint8List? jpeg;
}

Future<Uint8List> writeDocx(List<DocxPage> pages) =>
    Isolate.run(() => buildDocx(pages));

Uint8List buildDocx(List<DocxPage> pages) {
  final archive = Archive();
  void text(String name, String content) {
    archive.addFile(ArchiveFile.bytes(name, utf8.encode(content)));
  }

  final body = StringBuffer();
  final images = StringBuffer();
  final fit = FontFit();
  void image(String id, String file, Uint8List bytes) {
    archive.addFile(ArchiveFile.bytes('word/media/$file', bytes));
    images.write('<Relationship Id="$id" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
        'Target="media/$file"/>');
  }

  var id = 1000;
  for (var i = 0; i < pages.length; i++) {
    final page = pages[i];
    final section = _section(page);
    final last = i == pages.length - 1;
    final jpeg = page.jpeg;
    if (jpeg != null) {
      image('rImg$i', 'page$i.jpg', jpeg);
      body.write('<w:p><w:pPr><w:spacing w:before="0" w:after="0"/>'
          '<w:jc w:val="center"/>${last ? '' : section}</w:pPr>'
          '${_picture(i, page)}</w:p>');
    } else {
      final blocks = page.layout?.blocks ?? const <TextBlock>[];
      final host = StringBuffer();
      final art = page.art;
      if (art != null) {
        image('rArt$i', 'art$i.${art.isPng ? 'png' : 'jpg'}', art.bytes);
        host.write('<w:r><w:drawing>${_artwork(art, 'rArt$i', id++)}</w:drawing></w:r>');
      }
      for (final box in page.boxes ?? const <TextBlock>[]) {
        host.write('<w:r><mc:AlternateContent><mc:Choice Requires="wps"><w:drawing>'
            '${_textBox(box, id++, fit)}'
            '</w:drawing></mc:Choice></mc:AlternateContent></w:r>');
      }
      final ends = blocks.isEmpty && !last;
      if (host.isNotEmpty || ends) {
        // One very low line that carries everything with a fixed place.
        body.write('<w:p><w:pPr><w:spacing w:before="0" w:after="0" '
            'w:line="20" w:lineRule="exact"/><w:rPr><w:sz w:val="2"/></w:rPr>'
            '${ends ? section : ''}</w:pPr>$host</w:p>');
      }
      for (var b = 0; b < blocks.length; b++) {
        body.write(_paragraph(
            blocks[b],
            b == 0 ? null : blocks[b - 1],
            page.layout!.left,
            b == blocks.length - 1 && !last ? section : ''));
      }
    }
    if (last) body.write(section);
  }

  const xml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  text(
      '[Content_Types].xml',
      '$xml<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Default Extension="jpg" ContentType="image/jpeg"/>'
          '<Default Extension="png" ContentType="image/png"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
          '</Types>');
  text(
      '_rels/.rels',
      '$xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="$rel/officeDocument" Target="word/document.xml"/></Relationships>');
  text(
      'word/_rels/document.xml.rels',
      '$xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="$rel/styles" Target="styles.xml"/>$images</Relationships>');
  text(
      'word/styles.xml',
      '$xml<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/>'
          '<w:sz w:val="22"/><w:lang w:val="id-ID"/></w:rPr></w:rPrDefault>'
          '<w:pPrDefault><w:pPr><w:spacing w:after="120"/></w:pPr></w:pPrDefault></w:docDefaults>'
          '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
          '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/>'
          '<w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
          '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="120"/><w:outlineLvl w:val="0"/></w:pPr>'
          '<w:rPr><w:b/></w:rPr></w:style></w:styles>');
  text(
      'word/document.xml',
      '$xml<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
          'xmlns:r="$rel" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
          'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture" '
          'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" '
          'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape">'
          '<w:body>$body</w:body></w:document>');
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}

int _twips(double points) => (points * 20).round();
int _emu(double points) => (points * 12700).round();

/// Parts of the font size above and below the baseline, for Arial and Times.
const ascent = .905, lineHeight = 1.149;

String _section(DocxPage page) {
  final layout = page.layout;
  double margin(double v) => v.clamp(14.0, page.width / 3);
  final left = layout == null ? 18.0 : margin(layout.left);
  // A little extra width, since the font may be wider than the original.
  final right =
      layout == null ? 18.0 : margin(page.width - layout.right - 4);
  final first = layout?.blocks.firstOrNull;
  final top = first == null
      ? 18.0
      : _top(first).clamp(14.0, page.height * .8);
  final landscape = page.width > page.height ? ' w:orient="landscape"' : '';
  return '<w:sectPr><w:type w:val="nextPage"/>'
      '<w:pgSz w:w="${_twips(page.width)}" w:h="${_twips(page.height)}"$landscape/>'
      '<w:pgMar w:top="${_twips(top)}" w:right="${_twips(right)}" '
      'w:bottom="280" w:left="${_twips(left)}" '
      'w:header="0" w:footer="0" w:gutter="0"/></w:sectPr>';
}

/// Line spacing as a multiple of a single line.
double _multiple(TextBlock b) =>
    (b.pitch / (b.size * lineHeight)).clamp(.7, 3.0);

/// Where the first line has to start for its baseline to be right.
double _top(TextBlock b) =>
    b.lines.first.baseline -
    ascent * b.size -
    (_multiple(b) - 1) * lineHeight * b.size;

double _bottom(TextBlock b) =>
    b.lines.last.baseline + (lineHeight - ascent) * b.size;

String _run(String text, CharStyle? style, double size, {double spacing = 0}) {
  final look = style == null
      ? ''
      : '<w:rFonts w:ascii="${style.family}" w:hAnsi="${style.family}" w:cs="${style.family}"/>'
          '<w:b w:val="${style.bold ? 1 : 0}"/>'
          '${style.italic ? '<w:i/>' : ''}'
          '${style.color == '000000' ? '' : '<w:color w:val="${style.color}"/>'}';
  final gap = (spacing * 20).round();
  final properties = '<w:rPr>$look${gap == 0 ? '' : '<w:spacing w:val="$gap"/>'}'
      '<w:sz w:val="${((style?.size ?? size) * 2).round().clamp(4, 800)}"/></w:rPr>';
  return text
      .split('\t')
      .map((t) => t.isEmpty
          ? ''
          : '<w:r>$properties<w:t xml:space="preserve">${xmlEscape(t)}</w:t></w:r>')
      .join('<w:r><w:tab/></w:r>');
}

String _paragraph(
    TextBlock block, TextBlock? above, double pageLeft, String section) {
  var before = above == null ? 0.0 : _top(block) - _bottom(above);
  // Leaves some slack in wide gaps, so that a page does not run over.
  if (before > 60) before -= 18;
  final centered = block.align == BlockAlign.center;
  // Only the first line of a block can stand further in or out.
  final body = block.lines.length > 1
      ? block.lines.skip(1).map((l) => l.left).reduce(math.min)
      : block.left;
  final indent = centered ? 0.0 : math.max(0.0, body - pageLeft);
  final first = centered ? 0.0 : block.lines.first.left - pageLeft - indent;
  final tabs = [
    for (final x in block.lines.first.tabs)
      if (x > pageLeft)
        '<w:tab w:val="left" w:pos="${_twips(x - pageLeft)}"/>',
  ].join();
  final properties = '${block.isHeading ? '<w:pStyle w:val="Heading1"/>' : ''}'
      '${tabs.isEmpty ? '' : '<w:tabs>$tabs</w:tabs>'}'
      '<w:spacing w:before="${_twips(before.clamp(0, 1500))}" w:after="0" '
      'w:line="${(240 * _multiple(block)).round()}" w:lineRule="auto"/>'
      '${indent < 1 && first.abs() < 1 ? '' : '<w:ind w:left="${_twips(indent)}" ${first < 0 ? 'w:hanging' : 'w:firstLine'}="${_twips(first.abs())}"/>'}'
      '${switch (block.align) {
    BlockAlign.center => '<w:jc w:val="center"/>',
    BlockAlign.justify => '<w:jc w:val="both"/>',
    BlockAlign.left => '',
  }}';
  return '<w:p><w:pPr>$properties$section</w:pPr>'
      '${block.runs.map((r) => _run(r.text, r.style, block.size)).join()}</w:p>';
}

String _anchor(int id, String name, double x, double y, double w, double h,
        {required bool behind, required String uri, required String content}) =>
    '<wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" '
    'relativeHeight="$id" behindDoc="${behind ? 1 : 0}" locked="0" layoutInCell="1" allowOverlap="1">'
    '<wp:simplePos x="0" y="0"/>'
    '<wp:positionH relativeFrom="page"><wp:posOffset>${_emu(x)}</wp:posOffset></wp:positionH>'
    '<wp:positionV relativeFrom="page"><wp:posOffset>${_emu(y)}</wp:posOffset></wp:positionV>'
    '<wp:extent cx="${_emu(w)}" cy="${_emu(h)}"/><wp:effectExtent l="0" t="0" r="0" b="0"/>'
    '<wp:wrapNone/><wp:docPr id="$id" name="$name $id"/><wp:cNvGraphicFramePr/>'
    '<a:graphic><a:graphicData uri="$uri">$content</a:graphicData></a:graphic></wp:anchor>';

String _rectangle(double w, double h) =>
    '<a:xfrm><a:off x="0" y="0"/><a:ext cx="${_emu(w)}" cy="${_emu(h)}"/></a:xfrm>'
    '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>';

String _artwork(PageArt art, String relation, int id) => _anchor(
    id, tr('Gambar', 'Picture'), art.left, art.top, art.width, art.height,
    behind: true,
    uri: 'http://schemas.openxmlformats.org/drawingml/2006/picture',
    content: '<pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="art"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$relation"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr>${_rectangle(art.width, art.height)}</pic:spPr></pic:pic>');

String _textBox(TextBlock b, int id, FontFit fit) {
  // Room on both sides, so that a wider font does not wrap.
  final pad = math.max(12.0, b.size);
  final centered = b.align == BlockAlign.center;
  final w = b.right - b.left + 2 * pad;
  final h = _bottom(b) - _top(b) + b.size * .3;
  final lines = [
    for (final l in b.lines)
      () {
        final style = l.style;
        final spacing = style == null
            ? 0.0
            : fit.spacing(l.text, l.right - l.left,
                family: style.family, bold: style.bold, size: style.size);
        return l.runs
            .map((r) => _run(r.text, r.style, l.size, spacing: spacing))
            .join();
      }(),
  ];
  return _anchor(id, tr('Teks', 'Text'), b.left - pad, _top(b), w, h,
      behind: false,
      uri: 'http://schemas.microsoft.com/office/word/2010/wordprocessingShape',
      content: '<wps:wsp><wps:cNvSpPr txBox="1"/><wps:spPr>${_rectangle(w, h)}'
          '<a:noFill/><a:ln><a:noFill/></a:ln></wps:spPr><wps:txbx><w:txbxContent>'
          '<w:p><w:pPr><w:spacing w:before="0" w:after="0" '
          'w:line="${(240 * _multiple(b)).round()}" w:lineRule="auto"/>'
          '${centered ? '<w:jc w:val="center"/>' : ''}</w:pPr>'
          '${lines.join('<w:r><w:br/></w:r>')}</w:p></w:txbxContent></wps:txbx>'
          '<wps:bodyPr wrap="square" lIns="${centered ? 0 : _emu(pad)}" tIns="0" rIns="0" bIns="0" anchor="t">'
          '<a:noAutofit/></wps:bodyPr></wps:wsp>');
}

String _picture(int i, DocxPage page) {
  final room = math.min((page.width - 36) / page.width,
      (page.height - 60) / page.height);
  final cx = (page.width * room * 12700).round();
  final cy = (page.height * room * 12700).round();
  return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
      '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="${i + 1}" name="Halaman ${i + 1}"/>'
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<pic:pic><pic:nvPicPr><pic:cNvPr id="${i + 1}" name="page$i.jpg"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="rImg$i"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
      '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';
}
