import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/text_layout.dart';
import 'docx_writer.dart' show ascent, lineHeight;
import 'font_fit.dart';
import 'ooxml.dart';
import 'pdf_page_reader.dart' show PageArt;

class PptxSlide {
  const PptxSlide(this.width, this.height, 
      {this.blocks = const [], this.jpeg, this.art});

  /// Page size in points.
  final double width, height;
  final List<TextBlock> blocks;
  final Uint8List? jpeg;

  /// Everything but the text, behind the text boxes.
  final PageArt? art;
}

Future<Uint8List> writePptx(List<PptxSlide> slides) =>
    Isolate.run(() => buildPptx(slides));

int _emu(double points) => (points * 12700).round();

const _ns = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="$officeRel" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
const _group = '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
    '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';

Uint8List buildPptx(List<PptxSlide> slides) {
  final out = OoxmlWriter();
  // PowerPoint accepts slides from 1 to 56 inches.
  final width = slides.first.width.clamp(72.0, 4032.0);
  final height = slides.first.height.clamp(72.0, 4032.0);

  final fit = FontFit();
  for (var i = 0; i < slides.length; i++) {
    final slide = slides[i];
    final f = math.min(width / slide.width, height / slide.height);
    final dx = (width - slide.width * f) / 2;
    final jpeg = slide.jpeg;
    final shapes = StringBuffer();
    if (jpeg != null) {
      out.binary('ppt/media/page$i.jpg', jpeg);
      shapes.write('<p:pic><p:nvPicPr><p:cNvPr id="2" name="Halaman ${i + 1}"/>'
          '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
          '<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
          '<p:spPr>${_frame(dx, 0, slide.width * f, slide.height * f)}</p:spPr></p:pic>');
    }
    final art = slide.art;
    final artFile = 'art$i.${art?.isPng ?? true ? 'png' : 'jpg'}';
    if (art != null) {
      out.binary('ppt/media/$artFile', art.bytes);
      shapes.write('<p:pic><p:nvPicPr><p:cNvPr id="3" name="Gambar ${i + 1}"/>'
          '<p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
          '<p:blipFill><a:blip r:embed="rId3"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
          '<p:spPr>${_frame(dx + art.left * f, art.top * f, art.width * f, art.height * f)}</p:spPr></p:pic>');
    }
    for (var b = 0; b < slide.blocks.length; b++) {
      shapes.write(_textBox(slide.blocks[b], b + 4, f, dx, fit));
    }
    out
      ..xml('ppt/slides/slide${i + 1}.xml',
          '$xmlHeader<p:sld $_ns><p:cSld><p:spTree>$_group$shapes</p:spTree></p:cSld>'
              '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>')
      ..relationships('ppt/slides/_rels/slide${i + 1}.xml.rels', {
        'rId1': ('slideLayout', '../slideLayouts/slideLayout1.xml'),
        if (jpeg != null) 'rId2': ('image', '../media/page$i.jpg'),
        if (art != null) 'rId3': ('image', '../media/$artFile'),
      });
  }

  const main = 'presentationml';
  out
    ..contentTypes({
      '/ppt/presentation.xml': '$main.presentation.main',
      '/ppt/slideMasters/slideMaster1.xml': '$main.slideMaster',
      '/ppt/slideLayouts/slideLayout1.xml': '$main.slideLayout',
      '/ppt/theme/theme1.xml': 'theme',
      for (var i = 1; i <= slides.length; i++)
        '/ppt/slides/slide$i.xml': '$main.slide',
    })
    ..relationships('_rels/.rels',
        {'rId1': ('officeDocument', 'ppt/presentation.xml')})
    ..xml(
        'ppt/presentation.xml',
        '$xmlHeader<p:presentation $_ns><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
            '<p:sldIdLst>${[for (var i = 0; i < slides.length; i++) '<p:sldId id="${256 + i}" r:id="rId${i + 3}"/>'].join()}</p:sldIdLst>'
            '<p:sldSz cx="${_emu(width)}" cy="${_emu(height)}"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>')
    ..relationships('ppt/_rels/presentation.xml.rels', {
      'rId1': ('slideMaster', 'slideMasters/slideMaster1.xml'),
      'rId2': ('theme', 'theme/theme1.xml'),
      for (var i = 0; i < slides.length; i++)
        'rId${i + 3}': ('slide', 'slides/slide${i + 1}.xml'),
    })
    ..xml(
        'ppt/slideMasters/slideMaster1.xml',
        '$xmlHeader<p:sldMaster $_ns><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
            '<p:spTree>$_group</p:spTree></p:cSld>'
            '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
            '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
            '<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>')
    ..relationships('ppt/slideMasters/_rels/slideMaster1.xml.rels', {
      'rId1': ('slideLayout', '../slideLayouts/slideLayout1.xml'),
      'rId2': ('theme', '../theme/theme1.xml'),
    })
    ..xml(
        'ppt/slideLayouts/slideLayout1.xml',
        '$xmlHeader<p:sldLayout $_ns type="blank" preserve="1"><p:cSld name="Blank"><p:spTree>$_group</p:spTree></p:cSld>'
            '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>')
    ..relationships('ppt/slideLayouts/_rels/slideLayout1.xml.rels',
        {'rId1': ('slideMaster', '../slideMasters/slideMaster1.xml')})
    ..xml('ppt/theme/theme1.xml', _theme());
  return out.build();
}

String _frame(double x, double y, double w, double h) =>
    '<a:xfrm><a:off x="${_emu(x)}" y="${_emu(y)}"/><a:ext cx="${_emu(w)}" cy="${_emu(h)}"/></a:xfrm>'
    '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>';

String _textBox(TextBlock b, int id, double f, double dx, FontFit fit) {
  final multiple = (b.pitch / (b.size * lineHeight)).clamp(.7, 3.0);
  final top = b.lines.first.baseline -
      ascent * b.size -
      (multiple - 1) * lineHeight * b.size;
  final height = b.lines.last.baseline + (lineHeight - ascent) * b.size - top;
  final lines = [
    for (final l in b.lines)
      () {
        final style = l.style;
        final spacing = style == null
            ? 0.0
            : fit.spacing(l.text, l.right - l.left,
                family: style.family, bold: style.bold, size: style.size);
        return [
          for (final r in l.runs) _textRun(r, l.size, f, spacing, b.isHeading),
        ].join();
      }(),
  ];
  // Lines break where the page breaks them, so the box never wraps.
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Teks $id"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
      '<p:spPr>${_frame(dx + b.left * f, top * f, (b.right - b.left) * f, height * f)}<a:noFill/></p:spPr>'
      '<p:txBody><a:bodyPr wrap="none" lIns="0" tIns="0" rIns="0" bIns="0"><a:noAutofit/></a:bodyPr><a:lstStyle/>'
      '<a:p><a:pPr${b.align == BlockAlign.center ? ' algn="ctr"' : ''}>'
      '<a:lnSpc><a:spcPct val="${(multiple * 100000).round()}"/></a:lnSpc></a:pPr>'
      '${lines.join('<a:br/>')}</a:p></p:txBody></p:sp>';
}

String _textRun(
    TextRun r, double lineSize, double f, double spacing, bool heading) {
  final style = r.style;
  final size =
      ((style?.size ?? lineSize) * f * 100).round().clamp(100, 400000);
  final gap = (spacing * f * 100).round();
  final look = style == null
      ? ''
      : '<a:solidFill><a:srgbClr val="${style.color}"/></a:solidFill>'
          '<a:latin typeface="${style.family}"/><a:cs typeface="${style.family}"/>';
  return '<a:r><a:rPr lang="id-ID" sz="$size"'
      '${style?.bold ?? heading ? ' b="1"' : ''}'
      '${style?.italic ?? false ? ' i="1"' : ''}'
      '${gap == 0 ? '' : ' spc="$gap"'}>$look</a:rPr>'
      '<a:t>${xmlEscape(r.text.replaceAll('\t', '    '))}</a:t></a:r>';
}

String _theme() {
  const colors = {
    'dk1': '000000', 'lt1': 'FFFFFF', 'dk2': '141B2E', 'lt2': 'F3F5FA', //
    'accent1': '1F3A8A', 'accent2': 'B42318', 'accent3': '166534',
    'accent4': '8A4B00', 'accent5': '3F3F46', 'accent6': '5B21B6',
    'hlink': '1F3A8A', 'folHlink': '5B21B6',
  };
  const fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
  const line = '<a:ln w="9525">$fill</a:ln>';
  const effect = '<a:effectStyle><a:effectLst/></a:effectStyle>';
  const font = '<a:latin typeface="Arial"/><a:ea typeface=""/><a:cs typeface=""/>';
  return '$xmlHeader<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="DocNalar"><a:themeElements>'
      '<a:clrScheme name="DocNalar">${colors.entries.map((e) => '<a:${e.key}><a:srgbClr val="${e.value}"/></a:${e.key}>').join()}</a:clrScheme>'
      '<a:fontScheme name="DocNalar"><a:majorFont>$font</a:majorFont><a:minorFont>$font</a:minorFont></a:fontScheme>'
      '<a:fmtScheme name="DocNalar"><a:fillStyleLst>$fill$fill$fill</a:fillStyleLst><a:lnStyleLst>$line$line$line</a:lnStyleLst>'
      '<a:effectStyleLst>$effect$effect$effect</a:effectStyleLst><a:bgFillStyleLst>$fill$fill$fill</a:bgFillStyleLst></a:fmtScheme>'
      '</a:themeElements></a:theme>';
}
