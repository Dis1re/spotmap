import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotmap/data/app_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('настройки сохраняются и загружаются', () async {
    final store = AppSettingsStore();
    const settings = AppSettings(
      themeMode: ThemeMode.dark,
      onboardingSeen: true,
      backgroundLocationEnabled: true,
      notificationsEnabled: false,
      notificationHour: 9,
      notificationMinute: 30,
      notifyFacts: false,
      notifyProgress: true,
      notifyNearby: false,
      notifyAchievements: true,
      notifyRoutes: false,
    );

    await store.save(settings);
    final loaded = await AppSettingsStore().load();

    expect(loaded.themeMode, ThemeMode.dark);
    expect(loaded.onboardingSeen, isTrue);
    expect(loaded.backgroundLocationEnabled, isTrue);
    expect(loaded.notificationsEnabled, isFalse);
    expect(loaded.notificationHour, 9);
    expect(loaded.notificationMinute, 30);
    expect(loaded.notifyFacts, isFalse);
    expect(loaded.notifyProgress, isTrue);
    expect(loaded.notifyNearby, isFalse);
    expect(loaded.notifyAchievements, isTrue);
    expect(loaded.notifyRoutes, isFalse);
  });

  test('по умолчанию тема системная и онбординг не пройден', () async {
    final loaded = await AppSettingsStore().load();

    expect(loaded.themeMode, ThemeMode.system);
    expect(loaded.onboardingSeen, isFalse);
    expect(loaded.notificationsEnabled, isTrue);
    expect(loaded.notificationHour, 19);
  });

  test('copyWith меняет только нужные поля', () {
    const settings = AppSettings();
    final next = settings.copyWith(themeMode: ThemeMode.light);

    expect(next.themeMode, ThemeMode.light);
    expect(next.onboardingSeen, settings.onboardingSeen);
    expect(next.notifyFacts, settings.notifyFacts);
  });
}
