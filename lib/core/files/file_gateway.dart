import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import '../../core/l10n.dart';

class PickedDocument {
  const PickedDocument(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Everything that crosses the app boundary goes through here, and only after
/// the user has chosen it in a system dialog.
class FileGateway {
  FileGateway(this._temp);
  final Directory _temp;

  bool get hasCamera => Platform.isAndroid || Platform.isIOS;
  bool get hasGallery => Platform.isAndroid || Platform.isIOS;

  Future<PickedDocument?> pickFile() async {
    final file = await FilePicker.pickFile();
    return file == null
        ? null
        : PickedDocument(file.name, await file.readAsBytes());
  }

  /// Opens the system picker for files with these extensions.
  Future<List<PickedDocument>> pickTyped(List<String> extensions,
      {required bool multiple}) async {
    final files = multiple
        ? await FilePicker.pickFiles(
            type: FileType.custom, allowedExtensions: extensions)
        : [
            ?await FilePicker.pickFile(
                type: FileType.custom, allowedExtensions: extensions),
          ];
    return [
      for (final f in files) PickedDocument(f.name, await f.readAsBytes()),
    ];
  }

  Future<PickedDocument?> pickImage({required bool camera}) async {
    final file = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      requestFullMetadata: false,
    );
    return _take(file, deleteAfter: true);
  }

  /// Android may stop the app while the camera is open.
  Future<PickedDocument?> recoverLostImage() async {
    if (!Platform.isAndroid) return null;
    final lost = await ImagePicker().retrieveLostData();
    final files = lost.files;
    if (lost.isEmpty || files == null || files.isEmpty) return null;
    return _take(files.first, deleteAfter: true);
  }

  Future<PickedDocument?> _take(XFile? file, {required bool deleteAfter}) async {
    if (file == null) return null;
    final picked = PickedDocument(file.name, await file.readAsBytes());
    // image_picker hands over a copy in the app cache.
    if (deleteAfter) {
      try {
        await File(file.path).delete();
      } on FileSystemException {
        // Android clears the cache itself if this fails.
      }
    }
    return picked;
  }

  /// Returns false when the user cancels.
  Future<bool> saveAs(String name, Uint8List bytes) async =>
      await FilePicker.saveFile(fileName: name, bytes: bytes) != null;

  Directory get _shareFolder => Directory(p.join(_temp.path, 'docnalar_share'));

  /// [origin] anchors the share popover, which iPads require.
  Future<void> share(String name, Uint8List bytes,
      {required Rect origin, String mimeType = 'application/pdf'}) async {
    // Receiving apps may still read the file after the sheet closes, so it is
    // removed before the next share and at the next start instead.
    await clearShared();
    await _shareFolder.create(recursive: true);
    final file = File(p.join(_shareFolder.path, name));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: mimeType)],
      sharePositionOrigin: origin,
    ));
  }

  Future<void> clearShared() async {
    if (await _shareFolder.exists()) {
      try {
        await _shareFolder.delete(recursive: true);
      } on FileSystemException {
        // Still open in another app on Windows; retried at the next start.
      }
    }
  }
}

/// Safe on every target file system.
String exportFileName(String original, String purpose,
    {String extension = 'pdf'}) {
  String clean(String s) => s
      .replaceAll(RegExp(r'[^\p{L}\p{N}._ -]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final base = clean(p.basenameWithoutExtension(original));
  final name = tr('${base.isEmpty ? 'Dokumen' : base} - ${clean(purpose)}', '${base.isEmpty ? 'Document' : base} - ${clean(purpose)}');
  return '${name.length > 100 ? name.substring(0, 100).trim() : name}.$extension';
}
