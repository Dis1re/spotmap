import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Пользовательские настройки приложения.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.onboardingSeen = false,
    this.backgroundLocationEnabled = false,
    this.notificationsEnabled = true,
    this.notificationHour = 19,
    this.notificationMinute = 0,
    this.notifyFacts = true,
    this.notifyProgress = true,
    this.notifyNearby = true,
    this.notifyAchievements = true,
    this.notifyRoutes = true,
  });

  final ThemeMode themeMode;
  final bool onboardingSeen;
  final bool backgroundLocationEnabled;
  final bool notificationsEnabled;
  final int notificationHour;
  final int notificationMinute;
  final bool notifyFacts;
  final bool notifyProgress;
  final bool notifyNearby;
  final bool notifyAchievements;
  final bool notifyRoutes;

  TimeOfDay get notificationTime =>
      TimeOfDay(hour: notificationHour, minute: notificationMinute);

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? onboardingSeen,
    bool? backgroundLocationEnabled,
    bool? notificationsEnabled,
    int? notificationHour,
    int? notificationMinute,
    bool? notifyFacts,
    bool? notifyProgress,
    bool? notifyNearby,
    bool? notifyAchievements,
    bool? notifyRoutes,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      backgroundLocationEnabled:
          backgroundLocationEnabled ?? this.backgroundLocationEnabled,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      notificationHour: notificationHour ?? this.notificationHour,
      notificationMinute: notificationMinute ?? this.notificationMinute,
      notifyFacts: notifyFacts ?? this.notifyFacts,
      notifyProgress: notifyProgress ?? this.notifyProgress,
      notifyNearby: notifyNearby ?? this.notifyNearby,
      notifyAchievements: notifyAchievements ?? this.notifyAchievements,
      notifyRoutes: notifyRoutes ?? this.notifyRoutes,
    );
  }
}

class AppSettingsStore {
  static const _themeKey = 'settings_theme_mode_v1';
  static const _onboardingKey = 'settings_onboarding_seen_v1';
  static const _backgroundLocationKey = 'settings_background_location_v1';
  static const _notificationsEnabledKey = 'settings_notifications_enabled_v1';
  static const _notificationHourKey = 'settings_notification_hour_v1';
  static const _notificationMinuteKey = 'settings_notification_minute_v1';
  static const _notifyFactsKey = 'settings_notify_facts_v1';
  static const _notifyProgressKey = 'settings_notify_progress_v1';
  static const _notifyNearbyKey = 'settings_notify_nearby_v1';
  static const _notifyAchievementsKey = 'settings_notify_achievements_v1';
  static const _notifyRoutesKey = 'settings_notify_routes_v1';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    const defaults = AppSettings();
    final themeName = prefs.getString(_themeKey);
    final themeMode = ThemeMode.values.firstWhere(
      (mode) => mode.name == themeName,
      orElse: () => defaults.themeMode,
    );

    return AppSettings(
      themeMode: themeMode,
      onboardingSeen: prefs.getBool(_onboardingKey) ?? defaults.onboardingSeen,
      backgroundLocationEnabled:
          prefs.getBool(_backgroundLocationKey) ??
          defaults.backgroundLocationEnabled,
      notificationsEnabled:
          prefs.getBool(_notificationsEnabledKey) ??
          defaults.notificationsEnabled,
      notificationHour:
          prefs.getInt(_notificationHourKey) ?? defaults.notificationHour,
      notificationMinute:
          prefs.getInt(_notificationMinuteKey) ?? defaults.notificationMinute,
      notifyFacts: prefs.getBool(_notifyFactsKey) ?? defaults.notifyFacts,
      notifyProgress:
          prefs.getBool(_notifyProgressKey) ?? defaults.notifyProgress,
      notifyNearby: prefs.getBool(_notifyNearbyKey) ?? defaults.notifyNearby,
      notifyAchievements:
          prefs.getBool(_notifyAchievementsKey) ?? defaults.notifyAchievements,
      notifyRoutes: prefs.getBool(_notifyRoutesKey) ?? defaults.notifyRoutes,
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, settings.themeMode.name);
    await prefs.setBool(_onboardingKey, settings.onboardingSeen);
    await prefs.setBool(
      _backgroundLocationKey,
      settings.backgroundLocationEnabled,
    );
    await prefs.setBool(
      _notificationsEnabledKey,
      settings.notificationsEnabled,
    );
    await prefs.setInt(_notificationHourKey, settings.notificationHour);
    await prefs.setInt(_notificationMinuteKey, settings.notificationMinute);
    await prefs.setBool(_notifyFactsKey, settings.notifyFacts);
    await prefs.setBool(_notifyProgressKey, settings.notifyProgress);
    await prefs.setBool(_notifyNearbyKey, settings.notifyNearby);
    await prefs.setBool(_notifyAchievementsKey, settings.notifyAchievements);
    await prefs.setBool(_notifyRoutesKey, settings.notifyRoutes);
  }
}
