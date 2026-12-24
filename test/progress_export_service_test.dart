import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:spotmap/data/app_settings.dart';
import 'package:spotmap/services/progress_export_service.dart';

void main() {
  test('экспорт и разбор резервной копии', () {
    final data = ProgressExportService.buildBackup(
      visitedIds: {'node/1'},
      exploredZones: {'10_20'},
      locationOverrides: {'node/1': const LatLng(56.85, 53.20)},
      announcedAchievements: {'first_spot'},
      settings: const AppSettings(
        themeMode: ThemeMode.dark,
        notificationHour: 8,
        notifyFacts: false,
      ),
      notes: {'node/1': 'Красивый вид на пруд'},
    );

    expect(data['version'], ProgressExportService.backupVersion);
    expect(ProgressExportService.readStringSet(data, 'visitedIds'), {'node/1'});
    expect(ProgressExportService.readStringSet(data, 'exploredZones'), {
      '10_20',
    });

    final overrides = ProgressExportService.readLocationOverrides(data);
    expect(overrides['node/1']!.latitude, closeTo(56.85, 1e-9));
    expect(ProgressExportService.readNotes(data), {
      'node/1': 'Красивый вид на пруд',
    });

    final settings = ProgressExportService.readSettings(
      const AppSettings(),
      data,
    );
    expect(settings, isNotNull);
    expect(settings!.themeMode, ThemeMode.dark);
    expect(settings.notificationHour, 8);
    expect(settings.notifyFacts, isFalse);
    expect(settings.notifyProgress, isTrue);
  });
}
