import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Icons of the paired device's apps, so they show while it is away too.
/// AppIcons.kt fills the same folder on a phone.
class IconStore {
  final Directory folder;
  const IconStore(this.folder);

  /// Icons are 64 to 96 pixels wide; far more than one needs.
  static const maxBytes = 64 * 1024;
  static const _png = [0x89, 0x50, 0x4E, 0x47];

  // Hashed, because names come from another device and may hold anything.
  File _file(String app) =>
      File(p.join(folder.path, '${sha1.convert(utf8.encode(app))}.png'));

  bool has(String app) => _file(app).existsSync();

  Future<Uint8List?> read(String app) async {
    final file = _file(app);
    return await file.exists() ? await file.readAsBytes() : null;
  }

  /// False if [bytes] can't be an icon.
  Future<bool> write(String app, Uint8List bytes) async {
    if (bytes.length > maxBytes || bytes.length < _png.length) return false;
    for (var i = 0; i < _png.length; i++) {
      if (bytes[i] != _png[i]) return false;
    }
    await folder.create(recursive: true);
    await _file(app).writeAsBytes(bytes, flush: true);
    return true;
  }
}
