import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Личные заметки пользователя к местам (хранятся локально).
class SpotNotesStore {
  static const _key = 'spot_notes_v1';

  /// Уведомляет открытые карточки об изменении заметок.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<Map<String, String>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      final result = <String, String>{};
      for (final entry in decoded.entries) {
        final text = entry.value?.toString().trim() ?? '';
        if (text.isNotEmpty) result[entry.key.toString()] = text;
      }
      return result;
    } catch (_) {
      return <String, String>{};
    }
  }

  static Future<String?> load(String spotId) async {
    final all = await loadAll();
    return all[spotId];
  }

  static Future<void> save(String spotId, String text) async {
    final trimmed = text.trim();
    final all = await loadAll();
    if (trimmed.isEmpty) {
      all.remove(spotId);
    } else {
      all[spotId] = trimmed;
    }
    await _write(all);
  }

  static Future<void> delete(String spotId) async {
    final all = await loadAll();
    if (all.remove(spotId) != null) {
      await _write(all);
    }
  }

  static Future<void> merge(Map<String, String> imported) async {
    if (imported.isEmpty) return;
    final all = await loadAll();
    for (final entry in imported.entries) {
      final text = entry.value.trim();
      if (text.isNotEmpty) all[entry.key] = text;
    }
    await _write(all);
  }

  static Future<void> _write(Map<String, String> notes) async {
    final prefs = await SharedPreferences.getInstance();
    if (notes.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, jsonEncode(notes));
    }
    revision.value++;
  }
}
