import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Заглушка для платформ без локального хранилища фото.
class PhotoStorage {
  const PhotoStorage._();

  static const bool isSupported = false;
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<String?> save(String spotId, XFile file) async => null;

  static Future<List<String>> list(String spotId) async => const [];

  static Future<Uint8List?> loadBytes(String path) async => null;

  static Future<void> delete(String path) async {}
}
