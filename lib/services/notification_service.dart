import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../data/app_settings.dart';
import '../data/nearby_store.dart';
import '../data/notification_content.dart';
import '../models/spot.dart';
import '../models/spot_details.dart';
import '../data/explored_zones_grid.dart';

/// Локальные уведомления и обработка тапа по ним.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// ID места, по которому тапнули уведомление. Карта слушает этот notifier.
  static final ValueNotifier<String?> pendingSpotId = ValueNotifier(null);

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> init() async {
    if (_initialized || !isSupported) return;

    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('Europe/Samara'));
      } catch (_) {
        // Оставляем UTC — лучше, чем падать.
      }
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          pendingSpotId.value = payload;
        }
      },
    );

    final launch = await _plugin.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (payload != null && payload.isNotEmpty) {
      pendingSpotId.value = payload;
    }

    _initialized = true;
  }

  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    return ph.Permission.notification.isGranted;
  }

  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    final status = await ph.Permission.notification.request();
    return status.isGranted;
  }

  Future<void> scheduleDaily({
    required AppSettings settings,
    required List<Spot> spots,
    required Map<String, SpotDetails> details,
    required Set<String> visitedIds,
    required int exploredZones,
    NearbyCandidate? nearby,
    DateTime? now,
  }) async {
    if (!isSupported) return;

    await _plugin.cancelAll();
    if (!settings.notificationsEnabled) return;
    if (!await hasPermission()) return;

    final messages = buildDailyMessages(
      settings: settings,
      spots: spots,
      details: details,
      visitedIds: visitedIds,
      exploredZones: exploredZones,
      totalZones: ExploredZonesGrid.allZones().length,
      nearby: nearby,
      now: now ?? DateTime.now(),
    );
    if (messages.isEmpty) return;

    const detailsAndroid = AndroidNotificationDetails(
      'spotmap_daily',
      'Факты и напоминания',
      channelDescription: 'Ежедневные факты о местах, прогресс и напоминания',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      icon: '@mipmap/ic_launcher',
    );
    const notificationDetails = NotificationDetails(
      android: detailsAndroid,
      iOS: DarwinNotificationDetails(),
    );

    for (var i = 0; i < messages.length; i++) {
      final message = messages[i];
      final date = message.scheduledAt;
      await _plugin.zonedSchedule(
        id: 1000 + i,
        title: message.title,
        body: message.body,
        scheduledDate: tz.TZDateTime(
          tz.local,
          date.year,
          date.month,
          date.day,
          date.hour,
          date.minute,
        ),
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: message.spotId,
      );
    }
  }

  Future<void> showTest() async {
    if (!isSupported || !await hasPermission()) return;
    const android = AndroidNotificationDetails(
      'spotmap_daily',
      'Факты и напоминания',
      channelDescription: 'Ежедневные факты о местах, прогресс и напоминания',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      icon: '@mipmap/ic_launcher',
    );
    await _plugin.show(
      id: 2000,
      title: 'Spotmap',
      body: 'Уведомления работают. Здесь будут факты о местах и напоминания.',
      notificationDetails: const NotificationDetails(
        android: android,
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  Future<void> cancelAll() async {
    if (!isSupported) return;
    await _plugin.cancelAll();
  }
}
