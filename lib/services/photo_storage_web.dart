import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Хранилище пользовательских фото в браузере (localStorage через
/// shared_preferences). Подходит для нескольких сжатых снимков на устройстве.
class PhotoStorage {
  const PhotoStorage._();

  static const bool isSupported = true;
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static const int maxBytes = 1600 * 1024;
  static const String _prefix = 'spot_photo_v1_';

  static String _safe(String spotId) =>
      spotId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  static String _prefixFor(String spotId) => '$_prefix${_safe(spotId)}_';

  static Future<String?> save(String spotId, XFile file) async {
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > maxBytes) return null;
      final prefs = await SharedPreferences.getInstance();
      final key =
          '${_prefixFor(spotId)}${DateTime.now().microsecondsSinceEpoch}';
      final ok = await prefs.setString(key, base64Encode(bytes));
      if (ok) revision.value++;
      return ok ? key : null;
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> list(String spotId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = _prefixFor(spotId);
      final keys =
          prefs.getKeys().where((key) => key.startsWith(prefix)).toList()
            ..sort((a, b) => b.compareTo(a));
      return keys;
    } catch (_) {
      return const [];
    }
  }

  static Future<Uint8List?> loadBytes(String path) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(path);
      if (raw == null || raw.isEmpty) return null;
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> delete(String path) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(path);
      revision.value++;
    } catch (_) {
      // Ничего не делаем: запись могла уже исчезнуть.
    }
  }
}
