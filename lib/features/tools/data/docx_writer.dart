import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../domain/text_layout.dart';

/// A page of the Word file: either editable text or a picture of a scan.
class DocxPage {
  const DocxPage.text(this.width, this.height, PageLayout this.layout)
      : jpeg = null;
  const DocxPage.picture(this.width, this.height, Uint8List this.jpeg)
      : layout = null;

  /// Page size in points.
  final double width, height;
  final PageLayout? layout;
  final Uint8List? jpeg;
}

/// Ratio of font size to the height of the character boxes PDFium reports.
const fontSizePerBoxHeight = 1.0;

Future<Uint8List> writeDocx(List<DocxPage> pages) =>
    Isolate.run(() => buildDocx(pages));

Uint8List buildDocx(List<DocxPage> pages) {
  final archive = Archive();
  void text(String name, String content) {
    archive.addFile(ArchiveFile.bytes(name, utf8.encode(content)));
  }

  final body = StringBuffer();
  final images = StringBuffer();
  for (var i = 0; i < pages.length; i++) {
    final page = pages[i];
    final section = _section(page);
    final last = i == pages.length - 1;
    final jpeg = page.jpeg;
    if (jpeg != null) {
      archive.addFile(ArchiveFile.bytes('word/media/page$i.jpg', jpeg));
      images.write('<Relationship Id="rImg$i" '
          'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
          'Target="media/page$i.jpg"/>');
      body.write('<w:p><w:pPr><w:spacing w:before="0" w:after="0"/>'
          '<w:jc w:val="center"/>${last ? '' : section}</w:pPr>'
          '${_picture(i, page)}</w:p>');
    } else {
      final blocks = page.layout!.blocks;
      for (var b = 0; b < blocks.length; b++) {
        final ends = b == blocks.length - 1 && !last;
        body.write(_paragraph(blocks[b], ends ? section : ''));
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
          'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
          '<w:body>$body</w:body></w:document>');
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}

int _twips(double points) => (points * 20).round();

String _section(DocxPage page) {
  final layout = page.layout;
  // Keep the margins of the original page, within sensible limits.
  final left = layout == null ? 18.0 : layout.left.clamp(28.0, 90.0);
  final right =
      layout == null ? 18.0 : (page.width - layout.right).clamp(28.0, 90.0);
  final vertical = layout == null ? 18 : 42;
  final landscape = page.width > page.height ? ' w:orient="landscape"' : '';
  return '<w:sectPr><w:type w:val="nextPage"/>'
      '<w:pgSz w:w="${_twips(page.width)}" w:h="${_twips(page.height)}"$landscape/>'
      '<w:pgMar w:top="${vertical * 20}" w:right="${_twips(right)}" '
      'w:bottom="${vertical * 20}" w:left="${_twips(left)}" '
      'w:header="0" w:footer="0" w:gutter="0"/></w:sectPr>';
}

String _paragraph(TextBlock block, String section) {
  final halfPoints =
      (block.height * fontSizePerBoxHeight * 2).round().clamp(12, 144);
  final runs = block.text.split('\t').map(_escape).map((t) =>
      '<w:r><w:rPr><w:sz w:val="$halfPoints"/></w:rPr>'
      '<w:t xml:space="preserve">$t</w:t></w:r>');
  return '<w:p><w:pPr>${block.isHeading ? '<w:pStyle w:val="Heading1"/>' : ''}'
      '${block.align == BlockAlign.center ? '<w:jc w:val="center"/>' : ''}$section</w:pPr>'
      '${runs.join('<w:r><w:tab/></w:r>')}</w:p>';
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

/// Also drops control characters, which are not allowed in XML.
String _escape(String s) => s
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');
