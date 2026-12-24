import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_settings.dart';

/// Экспорт и импорт прогресса в JSON.
class ProgressExportService {
  static const backupVersion = 1;

  static Map<String, dynamic> buildBackup({
    required Set<String> visitedIds,
    required Set<String> exploredZones,
    required Map<String, LatLng> locationOverrides,
    required Set<String> announcedAchievements,
    required AppSettings settings,
    Map<String, String> notes = const {},
  }) {
    return {
      'version': backupVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'visitedIds': visitedIds.toList()..sort(),
      'exploredZones': exploredZones.toList()..sort(),
      'locationOverrides': {
        for (final entry in locationOverrides.entries)
          entry.key: {
            'lat': entry.value.latitude,
            'lon': entry.value.longitude,
          },
      },
      'announcedAchievements': announcedAchievements.toList()..sort(),
      'notes': {
        for (final entry in notes.entries)
          if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
      },
      'settings': {
        'themeMode': settings.themeMode.name,
        'notificationsEnabled': settings.notificationsEnabled,
        'notificationHour': settings.notificationHour,
        'notificationMinute': settings.notificationMinute,
        'notifyFacts': settings.notifyFacts,
        'notifyProgress': settings.notifyProgress,
        'notifyNearby': settings.notifyNearby,
        'notifyAchievements': settings.notifyAchievements,
        'notifyRoutes': settings.notifyRoutes,
      },
    };
  }

  static Future<void> shareBackup(Map<String, dynamic> data) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = XFile.fromData(
      bytes,
      mimeType: 'application/json',
      name: 'spotmap_backup_$stamp.json',
    );
    await SharePlus.instance.share(
      ShareParams(files: [file], subject: 'Резервная копия Спотмапа'),
    );
  }

  static Future<Map<String, dynamic>?> pickBackup() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) return null;
    return Map<String, dynamic>.from(decoded);
  }

  static Set<String> readStringSet(Map<String, dynamic> data, String key) {
    final raw = data[key];
    if (raw is! List) return <String>{};
    return raw.map((item) => item.toString()).toSet();
  }

  static Map<String, LatLng> readLocationOverrides(Map<String, dynamic> data) {
    final raw = data['locationOverrides'];
    if (raw is! Map) return <String, LatLng>{};
    final result = <String, LatLng>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final lat = double.tryParse(value['lat']?.toString() ?? '');
      final lon = double.tryParse(value['lon']?.toString() ?? '');
      if (lat == null || lon == null) continue;
      result[entry.key.toString()] = LatLng(lat, lon);
    }
    return result;
  }

  static Map<String, String> readNotes(Map<String, dynamic> data) {
    final raw = data['notes'];
    if (raw is! Map) return <String, String>{};
    final result = <String, String>{};
    for (final entry in raw.entries) {
      final text = entry.value?.toString().trim() ?? '';
      if (text.isNotEmpty) result[entry.key.toString()] = text;
    }
    return result;
  }

  static AppSettings? readSettings(
    AppSettings current,
    Map<String, dynamic> data,
  ) {
    final raw = data['settings'];
    if (raw is! Map) return null;
    final values = Map<String, dynamic>.from(raw);
    final themeName = values['themeMode']?.toString();
    ThemeMode? theme;
    for (final mode in ThemeMode.values) {
      if (mode.name == themeName) {
        theme = mode;
        break;
      }
    }
    return current.copyWith(
      themeMode: theme,
      notificationsEnabled: _bool(values['notificationsEnabled']),
      notificationHour: _int(values['notificationHour']),
      notificationMinute: _int(values['notificationMinute']),
      notifyFacts: _bool(values['notifyFacts']),
      notifyProgress: _bool(values['notifyProgress']),
      notifyNearby: _bool(values['notifyNearby']),
      notifyAchievements: _bool(values['notifyAchievements']),
      notifyRoutes: _bool(values['notifyRoutes']),
    );
  }

  static bool? _bool(Object? value) => value is bool ? value : null;

  static int? _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
}
