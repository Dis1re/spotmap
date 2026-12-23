import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:latlong2/latlong.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_settings.dart';
import '../data/izhevsk_bounds.dart';
import '../services/location_service.dart';
import '../services/map_tile_cache.dart';
import '../services/notification_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.locationService,
    required this.tileCache,
    required this.onExport,
    required this.onImport,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final LocationService locationService;
  final MapTileCache? tileCache;
  final Future<String?> Function() onExport;
  final Future<String?> Function() onImport;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late AppSettings _settings = widget.settings;
  late final LatLngBounds _cityBounds = LatLngBounds(
    const LatLng(IzhevskBounds.south, IzhevskBounds.west),
    const LatLng(IzhevskBounds.north, IzhevskBounds.east),
  );

  PermissionSnapshot? _permissions;
  late int _cityTiles1115;
  late int _cityTiles1116;
  String _version = '';
  bool _busy = false;
  bool _downloading = false;
  int _downloadDone = 0;
  int _downloadTotal = 0;
  String? _offlineMessage;

  bool get _isWeb => kIsWeb;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cityTiles1115 = MapTileCache.tilesForBounds(_cityBounds, 11, 15).length;
    _cityTiles1116 = MapTileCache.tilesForBounds(_cityBounds, 11, 16).length;
    _refreshPermissions();
    _loadVersion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
    }
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _version = '${info.version} (${info.buildNumber})';
      });
    } catch (_) {
      // Версия не критична.
    }
  }

  Future<void> _refreshPermissions() async {
    final permissions = await widget.locationService.checkPermissions();
    if (!mounted) return;
    setState(() => _permissions = permissions);
  }

  void _update(AppSettings next) {
    setState(() => _settings = next);
    widget.onSettingsChanged(next);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _refreshPermissions();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestForeground() async {
    if (_isWeb) return;
    final enabled = _permissions?.locationServiceEnabled ?? true;
    if (!enabled) {
      await widget.locationService.openLocationSettings();
      return;
    }
    await widget.locationService.requestForegroundPermission();
  }

  Future<void> _requestBackground() async {
    if (_isWeb) return;
    final granted = await widget.locationService.requestBackgroundPermission();
    if (granted) {
      _update(_settings.copyWith(backgroundLocationEnabled: true));
      return;
    }
    if (!mounted) return;
    await _showBackgroundInstructions();
  }

  Future<void> _showBackgroundInstructions() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Как включить фоновую геолокацию'),
        content: const Text(
          'Откройте настройки приложения → Разрешения → Геолокация и выберите '
          '«Разрешить всегда». На Android без этого зоны не смогут открываться, '
          'когда приложение свёрнуто.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Понятно'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              widget.locationService.openAppSettings();
            },
            child: const Text('Открыть настройки'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBackground(bool value) async {
    if (!value) {
      _update(_settings.copyWith(backgroundLocationEnabled: false));
      return;
    }
    final always = _permissions?.alwaysGranted ?? false;
    if (always) {
      _update(_settings.copyWith(backgroundLocationEnabled: true));
    } else {
      await _run(_requestBackground);
    }
  }

  Future<void> _toggleNotifications(bool value) async {
    if (!value) {
      _update(_settings.copyWith(notificationsEnabled: false));
      return;
    }
    final granted = await widget.locationService
        .requestNotificationPermission();
    if (!mounted) return;
    await _refreshPermissions();
    if (!mounted) return;
    if (granted) {
      _update(_settings.copyWith(notificationsEnabled: true));
    } else {
      _showMessage('Уведомления запрещены в настройках устройства.');
    }
  }

  Future<void> _pickNotificationTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _settings.notificationTime,
      helpText: 'Время ежедневных уведомлений',
    );
    if (time == null || !mounted) return;
    _update(
      _settings.copyWith(
        notificationHour: time.hour,
        notificationMinute: time.minute,
      ),
    );
  }

  Future<void> _testNotification() async {
    final granted = await NotificationService.instance.hasPermission();
    if (!granted) {
      final requested = await widget.locationService
          .requestNotificationPermission();
      if (!mounted) return;
      if (!requested) {
        _showMessage('Сначала разрешите уведомления.');
        return;
      }
      await _refreshPermissions();
    }
    await NotificationService.instance.showTest();
    if (!mounted) return;
    _showMessage('Тестовое уведомление отправлено.');
  }

  Future<void> _downloadCity(int maxZoom) async {
    final cache = widget.tileCache;
    if (cache == null) {
      _showMessage('Кэш карты недоступен на этом устройстве.');
      return;
    }
    if (_downloading) return;

    setState(() {
      _downloading = true;
      _downloadDone = 0;
      _downloadTotal = 0;
      _offlineMessage = null;
    });

    try {
      final saved = await cache.prefetch(
        bounds: _cityBounds,
        minZoom: 11,
        maxZoom: maxZoom,
        limit: 2500,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _downloadDone = done;
            _downloadTotal = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _offlineMessage =
            'Сохранено $saved тайлов. Карта Ижевска доступна офлайн.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _offlineMessage = 'Не удалось скачать карту: $error';
      });
    }
  }

  Future<void> _clearCache() async {
    final cache = widget.tileCache;
    if (cache == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Очистить кэш карты?'),
        content: const Text(
          'Удалятся все сохранённые тайлы. Для загрузки карты снова '
          'понадобится интернет.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await cache.clear();
    if (!mounted) return;
    setState(() => _offlineMessage = 'Кэш карты очищен.');
    _showMessage('Кэш карты очищен.');
  }

  Future<void> _exportProgress() async {
    final message = await widget.onExport();
    if (!mounted || message == null) return;
    _showMessage(message);
  }

  Future<void> _importProgress() async {
    final message = await widget.onImport();
    if (!mounted || message == null) return;
    _showMessage(message);
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final permissions = _permissions;
    final foregroundGranted = permissions?.foregroundGranted ?? false;
    final alwaysGranted = permissions?.alwaysGranted ?? false;
    final notificationsGranted = permissions?.notificationsGranted ?? false;
    final backgroundActive =
        _settings.backgroundLocationEnabled && alwaysGranted;
    final showBackgroundBanner = !_isWeb && foregroundGranted && !alwaysGranted;
    final showForegroundBanner =
        !_isWeb &&
        permissions != null &&
        (!permissions.locationServiceEnabled || !foregroundGranted);
    final showNotificationBanner =
        !_isWeb &&
        permissions != null &&
        _settings.notificationsEnabled &&
        !notificationsGranted;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: SafeArea(
        top: false,
        bottom: true,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (showForegroundBanner)
              _Banner(
                icon: Icons.location_off_outlined,
                text: permissions.locationServiceEnabled
                    ? 'Геолокация запрещена. Без неё карта не сможет '
                          'открывать пройденные зоны.'
                    : 'Служба геолокации выключена. Включите её в настройках '
                          'телефона.',
                actionLabel: 'Настроить',
                onAction: () => _run(_requestForeground),
              ),
            if (showBackgroundBanner) ...[
              const SizedBox(height: 8),
              _Banner(
                icon: Icons.location_searching_outlined,
                text:
                    'Фоновая геолокация выключена — зоны не открываются, '
                    'когда приложение свёрнуто.',
                actionLabel: 'Настроить',
                onAction: () => _run(_requestBackground),
              ),
            ],
            if (showNotificationBanner) ...[
              const SizedBox(height: 8),
              _Banner(
                icon: Icons.notifications_off_outlined,
                text:
                    'Уведомления выключены — факты о местах и напоминания '
                    'не приходят.',
                actionLabel: 'Включить',
                onAction: () => _run(() async {
                  await widget.locationService.requestNotificationPermission();
                }),
              ),
            ],
            if (_isWeb) ...[
              const SizedBox(height: 8),
              const _Banner(
                icon: Icons.info_outline,
                text:
                    'На web фоновая геолокация и локальные уведомления '
                    'недоступны. Карта и остальные функции работают.',
              ),
            ],
            const SizedBox(height: 12),
            _SectionHeader(title: 'Геолокация', icon: Icons.my_location),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Фоновая геолокация'),
                    subtitle: const Text(
                      'Открывать зоны, даже когда приложение свёрнуто. '
                      'На Android появится постоянное уведомление.',
                    ),
                    secondary: const Icon(Icons.location_on_outlined),
                    value: backgroundActive,
                    onChanged: _isWeb || _busy
                        ? null
                        : (value) => _toggleBackground(value),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('Разрешения'),
                    subtitle: Text(_permissionLabel(permissions)),
                    trailing: _isWeb ? null : const Icon(Icons.chevron_right),
                    onTap: _isWeb
                        ? null
                        : () => _run(
                            foregroundGranted
                                ? _requestBackground
                                : _requestForeground,
                          ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.help_outline),
                    title: const Text('Почему это нужно?'),
                    onTap: _showWhyLocationDialog,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(
              title: 'Уведомления',
              icon: Icons.notifications_outlined,
            ),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Ежедневные уведомления'),
                    subtitle: const Text(
                      'Факты о местах, прогресс, достижения и «ты проходил рядом».',
                    ),
                    secondary: const Icon(Icons.notifications_active_outlined),
                    value: _settings.notificationsEnabled,
                    onChanged: _isWeb || _busy
                        ? null
                        : (value) => _toggleNotifications(value),
                  ),
                  if (_settings.notificationsEnabled) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.schedule_outlined),
                      title: const Text('Время'),
                      trailing: Text(
                        _settings.notificationTime.format(context),
                        style: theme.textTheme.titleSmall,
                      ),
                      onTap: _isWeb ? null : _pickNotificationTime,
                    ),
                    const Divider(height: 1),
                    _NotificationSwitch(
                      title: 'Факты о местах',
                      value: _settings.notifyFacts,
                      onChanged: (value) {
                        _update(_settings.copyWith(notifyFacts: value));
                      },
                    ),
                    _NotificationSwitch(
                      title: 'Прогресс карты',
                      value: _settings.notifyProgress,
                      onChanged: (value) {
                        _update(_settings.copyWith(notifyProgress: value));
                      },
                    ),
                    _NotificationSwitch(
                      title: 'Ты проходил рядом',
                      value: _settings.notifyNearby,
                      onChanged: (value) {
                        _update(_settings.copyWith(notifyNearby: value));
                      },
                    ),
                    _NotificationSwitch(
                      title: 'Достижения',
                      value: _settings.notifyAchievements,
                      onChanged: (value) {
                        _update(_settings.copyWith(notifyAchievements: value));
                      },
                    ),
                    _NotificationSwitch(
                      title: 'Маршруты',
                      value: _settings.notifyRoutes,
                      onChanged: (value) {
                        _update(_settings.copyWith(notifyRoutes: value));
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.send_outlined),
                      title: const Text('Проверить уведомление'),
                      onTap: _isWeb ? null : _testNotification,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(title: 'Оформление', icon: Icons.palette_outlined),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Система'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Светлая'),
                    ),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Тёмная')),
                  ],
                  selected: {_settings.themeMode},
                  onSelectionChanged: (selection) {
                    if (selection.isEmpty) return;
                    _update(_settings.copyWith(themeMode: selection.first));
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(title: 'Офлайн-карта', icon: Icons.map_outlined),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Весь Ижевск',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Тайлы OSM для всего города. 11–15: примерно '
                      '$_cityTiles1115 тайлов; 11–16: примерно '
                      '$_cityTiles1116 тайлов.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_downloading) ...[
                      LinearProgressIndicator(
                        value: _downloadTotal == 0
                            ? null
                            : _downloadDone / _downloadTotal,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _downloadTotal == 0
                            ? 'Готовим список тайлов…'
                            : '$_downloadDone из $_downloadTotal',
                        style: theme.textTheme.bodySmall,
                      ),
                    ] else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: widget.tileCache == null
                                ? null
                                : () => _downloadCity(15),
                            icon: const Icon(
                              Icons.download_for_offline_outlined,
                            ),
                            label: const Text('Скачать 11–15'),
                          ),
                          OutlinedButton.icon(
                            onPressed: widget.tileCache == null
                                ? null
                                : () => _downloadCity(16),
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Скачать 11–16'),
                          ),
                        ],
                      ),
                    if (_offlineMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(_offlineMessage!, style: theme.textTheme.bodySmall),
                    ],
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _downloading ? null : _clearCache,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Очистить кэш карты'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(title: 'Данные', icon: Icons.storage_outlined),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.ios_share_outlined),
                    title: const Text('Экспорт прогресса'),
                    subtitle: const Text(
                      'Посещения, зоны, правки координат и настройки',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _exportProgress,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.file_open_outlined),
                    title: const Text('Импорт прогресса'),
                    subtitle: const Text('Добавить данные из резервной копии'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _importProgress,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(title: 'О приложении', icon: Icons.info_outline),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.apps),
                    title: const Text('Спотмап'),
                    subtitle: Text(
                      _version.isEmpty
                          ? 'Карта культурных мест Ижевска'
                          : 'Версия $_version',
                    ),
                    onTap: _showAbout,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.bug_report_outlined),
                    title: const Text('Сообщить об ошибке'),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () =>
                        _openUrl('https://github.com/Dis1re/spotmap/issues'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.public),
                    title: const Text('OpenStreetMap'),
                    subtitle: const Text('Данные карты и мест'),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => _openUrl('https://www.openstreetmap.org/'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _permissionLabel(PermissionSnapshot? permissions) {
    if (permissions == null) return 'Проверяем…';
    if (!permissions.locationServiceEnabled) {
      return 'Служба геолокации выключена';
    }
    switch (permissions.locationPermission) {
      case LocationPermission.always:
        return 'Разрешена всегда';
      case LocationPermission.whileInUse:
        return 'Разрешена при использовании';
      case LocationPermission.deniedForever:
        return 'Запрещена навсегда';
      case LocationPermission.denied:
      case LocationPermission.unableToDetermine:
        return 'Не разрешена';
    }
  }

  Future<void> _showWhyLocationDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Зачем фоновая геолокация'),
        content: const Text(
          'Спотмап открывает пройденные зоны по GPS. Если разрешить геолокацию '
          '«Всегда», зоны будут открываться, даже когда приложение свёрнуто '
          'или экран выключен.\n\n'
          'На Android для этого система показывает постоянное уведомление. '
          'Без фонового режима зоны открываются только при открытом '
          'приложении.\n\n'
          'Данные геолокации остаются на устройстве и никуда не отправляются.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAbout() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Спотмап'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _version.isEmpty
                  ? 'Карта культурных мест Ижевска'
                  : 'Версия $_version',
            ),
            const SizedBox(height: 10),
            const Text(
              'Код — лицензия MIT.\n'
              'Данные — © OpenStreetMap contributors, ODbL 1.0.\n'
              'Тайлы карты — tile.openstreetmap.org.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      _showMessage('Не удалось открыть ссылку: $url');
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.onErrorContainer, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.onErrorContainer,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationSwitch extends StatelessWidget {
  const _NotificationSwitch({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      dense: true,
      title: Text(title),
      value: value,
      onChanged: onChanged,
    );
  }
}
