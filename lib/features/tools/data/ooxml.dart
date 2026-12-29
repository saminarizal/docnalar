import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../document/domain/document_source.dart';
import '../../../core/l10n.dart';

const xmlHeader = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const officeRel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const packageRel =
    'http://schemas.openxmlformats.org/package/2006/relationships';

/// Also drops control characters, which are not allowed in XML.
String xmlEscape(String s) => s
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// Collects parts and writes them as one Office file.
class OoxmlWriter {
  final _archive = Archive();

  void xml(String name, String content) =>
      _archive.addFile(ArchiveFile.bytes(name, utf8.encode(content)));

  void binary(String name, Uint8List bytes) =>
      _archive.addFile(ArchiveFile.bytes(name, bytes));

  void relationships(String name, Map<String, (String, String)> targets) => xml(
      name,
      '$xmlHeader<Relationships xmlns="$packageRel">'
      '${targets.entries.map((e) => '<Relationship Id="${e.key}" Type="$officeRel/${e.value.$1}" Target="${e.value.$2}"/>').join()}'
      '</Relationships>');

  void contentTypes(Map<String, String> overrides) => xml(
      '[Content_Types].xml',
      '$xmlHeader<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpg" ContentType="image/jpeg"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '${overrides.entries.map((e) => '<Override PartName="${e.key}" ContentType="application/vnd.openxmlformats-officedocument.${e.value}+xml"/>').join()}'
      '</Types>');

  Uint8List build() => Uint8List.fromList(ZipEncoder().encodeBytes(_archive));
}

/// Read access to the parts of an Office file.
class OoxmlReader {
  OoxmlReader._(this._files);

  static const _maxUnpacked = 400 * 1024 * 1024;
  final Map<String, ArchiveFile> _files;

  factory OoxmlReader.open(Uint8List bytes, {required String mainPart}) {
    if (bytes.length > 8 && bytes[0] == 0xD0 && bytes[1] == 0xCF) {
      throw DocumentException(
          tr('Berkas ini memakai format Office lama atau dilindungi kata sandi. '
          'Simpan ulang sebagai DOCX, XLSX, atau PPTX tanpa kata sandi.', 'This file uses an old Office format or has a password. Save it again as DOCX, XLSX or PPTX without a password.'));
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw DocumentException(tr('Berkas Office ini rusak.', 'This Office file is damaged.'));
    }
    var total = 0;
    final files = <String, ArchiveFile>{};
    for (final f in archive.files) {
      total += f.size;
      files[f.name] = f;
    }
    if (total > _maxUnpacked) {
      throw DocumentException(tr('Isi berkas ini terlalu besar.', 'The contents of this file are too large.'));
    }
    if (!files.containsKey(mainPart)) {
      throw DocumentException(tr('Jenis berkas tidak sesuai dengan alat ini.', 'This tool does not accept that type of file.'));
    }
    return OoxmlReader._(files);
  }

  Uint8List? bytes(String part) => _files[part]?.readBytes();

  XmlElement? xml(String part) {
    final data = bytes(part);
    if (data == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(data, allowMalformed: true))
          .rootElement;
    } on XmlException {
      return null;
    }
  }

  /// Relationship id to (type, full part name). External links are left out.
  Map<String, (String, String)> relations(String part) {
    final folder = p.posix.dirname(part);
    final root =
        xml(p.posix.join(folder, '_rels', '${p.posix.basename(part)}.rels'));
    return {
      if (root != null)
        for (final r in root.childElements)
          if (r.attr('TargetMode') != 'External')
            r.attr('Id') ?? '': (
              (r.attr('Type') ?? '').split('/').last,
              _resolve(folder, r.attr('Target') ?? ''),
            ),
    };
  }

  static String _resolve(String folder, String target) =>
      target.startsWith('/')
          ? target.substring(1)
          : p.posix.normalize(p.posix.join(folder, target));

  /// First related part of a type, such as the theme of a presentation.
  String? related(String part, String type) =>
      relations(part).values.where((r) => r.$1 == type).firstOrNull?.$2;
}

/// Lookups by qualified name, such as "w:p". Office always uses these prefixes.
extension XmlLookup on XmlElement {
  String? attr(String name) => attributes
      .where((a) => a.name.qualified == name)
      .firstOrNull
      ?.value;

  XmlElement? child(String name) =>
      childElements.where((e) => e.name.qualified == name).firstOrNull;

  Iterable<XmlElement> all(String name) =>
      childElements.where((e) => e.name.qualified == name);

  Iterable<XmlElement> deep(String name) =>
      descendantElements.where((e) => e.name.qualified == name);

  /// Follows a path of child names.
  XmlElement? at(List<String> path) {
    XmlElement? e = this;
    for (final name in path) {
      e = e?.child(name);
    }
    return e;
  }
}
