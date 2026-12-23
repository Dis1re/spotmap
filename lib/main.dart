import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_settings.dart';
import 'services/map_tile_cache.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = await AppSettingsStore().load();

  MapTileCache? tileCache;
  try {
    tileCache = await MapTileCache.create();
  } catch (error) {
    debugPrint('Не удалось открыть кэш карты: $error');
  }

  try {
    await NotificationService.instance.init();
  } catch (error) {
    debugPrint('Не удалось инициализировать уведомления: $error');
  }

  runApp(SpotMapApp(tileCache: tileCache, initialSettings: settings));
}
