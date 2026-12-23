import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Web-заглушка: локальные фото доступны только на телефоне.
class PhotoStorage {
  const PhotoStorage._();

  static const bool isSupported = false;

  static Future<String?> save(String spotId, XFile file) async => null;

  static Future<List<String>> list(String spotId) async => const [];

  static Future<Uint8List?> loadBytes(String path) async => null;

  static Future<void> delete(String path) async {}
}
