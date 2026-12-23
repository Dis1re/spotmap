import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

class LocationException implements Exception {
  const LocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Состояние разрешений, которое показываем в настройках и онбординге.
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.locationServiceEnabled,
    required this.locationPermission,
    required this.backgroundLocationGranted,
    required this.notificationsGranted,
  });

  final bool locationServiceEnabled;
  final LocationPermission locationPermission;
  final bool backgroundLocationGranted;
  final bool notificationsGranted;

  bool get foregroundGranted =>
      locationPermission == LocationPermission.whileInUse ||
      locationPermission == LocationPermission.always;

  bool get alwaysGranted =>
      locationPermission == LocationPermission.always &&
      backgroundLocationGranted;
}

/// Обёртка над geolocator и permission_handler.
class LocationService {
  static const _streamSettings = LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 5,
  );

  Future<Position> getCurrentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw const LocationException(
          'Геолокация выключена. Включите GPS и попробуйте снова.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw const LocationException('Доступ к геопозиции запрещён.');
      }

      if (permission == LocationPermission.deniedForever) {
        throw LocationException(
          kIsWeb
              ? 'Геолокация заблокирована. Нажмите на замок в адресной '
                    'строке браузера и разрешите доступ для этого сайта.'
              : 'Доступ к геопозиции запрещён навсегда. '
                    'Разрешите его в настройках приложения.',
        );
      }

      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
    } on LocationException {
      rethrow;
    } catch (error) {
      throw LocationException('Не удалось определить местоположение: $error');
    }
  }

  Future<PermissionSnapshot> checkPermissions() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    final location = await Geolocator.checkPermission();
    final background = kIsWeb
        ? false
        : await ph.Permission.locationAlways.isGranted;
    final notifications = kIsWeb
        ? false
        : await ph.Permission.notification.isGranted;

    return PermissionSnapshot(
      locationServiceEnabled: serviceEnabled,
      locationPermission: location,
      backgroundLocationGranted: background,
      notificationsGranted: notifications,
    );
  }

  Future<LocationPermission> requestForegroundPermission() async {
    if (kIsWeb) return Geolocator.checkPermission();
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission;
  }

  /// Запрос «Всегда». На Android 11+ система может открыть настройки.
  Future<bool> requestBackgroundPermission() async {
    if (kIsWeb) return false;
    final status = await ph.Permission.locationAlways.request();
    if (!status.isGranted) {
      await openAppSettings();
      return false;
    }
    return true;
  }

  Future<bool> requestNotificationPermission() async {
    if (kIsWeb) return false;
    final status = await ph.Permission.notification.request();
    return status.isGranted;
  }

  Future<bool> openAppSettings() async {
    if (kIsWeb) return false;
    return Geolocator.openAppSettings();
  }

  Future<bool> openLocationSettings() async {
    if (kIsWeb) return false;
    return Geolocator.openLocationSettings();
  }

  Stream<Position> positionStream({bool background = false}) {
    if (kIsWeb || !background) {
      return Geolocator.getPositionStream(locationSettings: _streamSettings);
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Спотмап',
            notificationText: 'Следим за прогулкой и открываем зоны',
            notificationChannelName: 'Пройденные зоны',
            enableWakeLock: true,
            setOngoing: true,
          ),
        ),
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return Geolocator.getPositionStream(
        locationSettings: AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
          pauseLocationUpdatesAutomatically: false,
        ),
      );
    }

    return Geolocator.getPositionStream(locationSettings: _streamSettings);
  }
}
