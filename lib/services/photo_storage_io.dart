import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Локальное хранилище пользовательских фото мест.
class PhotoStorage {
  const PhotoStorage._();

  static const bool isSupported = true;

  static Future<Directory> _dirFor(String spotId) async {
    final docs = await getApplicationDocumentsDirectory();
    final safeId = spotId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final dir = Directory('${docs.path}/spot_photos/$safeId');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<String?> save(String spotId, XFile file) async {
    try {
      final dir = await _dirFor(spotId);
      final bytes = await file.readAsBytes();
      final rawName = file.name;
      final dot = rawName.lastIndexOf('.');
      final ext = dot >= 0 ? rawName.substring(dot) : '.jpg';
      final name =
          '${DateTime.now().millisecondsSinceEpoch}_${bytes.length}$ext';
      final target = File('${dir.path}/$name');
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> list(String spotId) async {
    try {
      final dir = await _dirFor(spotId);
      final files = await dir
          .list()
          .where((entity) => entity is File)
          .cast<File>()
          .toList();
      files.sort((a, b) => b.path.compareTo(a.path));
      return files.map((file) => file.path).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<Uint8List?> loadBytes(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static Future<void> delete(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Ничего не делаем: файл мог уже исчезнуть.
    }
  }
}
