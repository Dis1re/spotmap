import 'dart:async';

import 'package:flutter/material.dart';

import 'data/app_settings.dart';
import 'screens/map_screen.dart';
import 'services/map_tile_cache.dart';

class SpotMapApp extends StatefulWidget {
  const SpotMapApp({super.key, this.tileCache, required this.initialSettings});

  final MapTileCache? tileCache;
  final AppSettings initialSettings;

  @override
  State<SpotMapApp> createState() => _SpotMapAppState();
}

class _SpotMapAppState extends State<SpotMapApp> {
  final _settingsStore = AppSettingsStore();
  late AppSettings _settings = widget.initialSettings;

  void _updateSettings(AppSettings next) {
    setState(() => _settings = next);
    unawaited(_settingsStore.save(next));
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF00695C);

    final lightTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: seed),
      scaffoldBackgroundColor: const Color(0xFFF6F4EF),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );

    final darkTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF121416),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );

    return MaterialApp(
      title: 'Spotmap — Ижевск',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: _settings.themeMode,
      home: MapScreen(
        tileCache: widget.tileCache,
        settings: _settings,
        onSettingsChanged: _updateSettings,
      ),
    );
  }
}
