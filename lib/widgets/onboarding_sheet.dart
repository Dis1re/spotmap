import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;

import '../data/app_settings.dart';
import '../services/location_service.dart';

/// Первый запуск: объясняем, зачем нужны геолокация «Всегда» и уведомления.
class OnboardingSheet extends StatefulWidget {
  const OnboardingSheet({
    super.key,
    required this.settings,
    required this.locationService,
    required this.onSettingsChanged,
    required this.onClose,
  });

  final AppSettings settings;
  final LocationService locationService;
  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback onClose;

  @override
  State<OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<OnboardingSheet>
    with WidgetsBindingObserver {
  late AppSettings _settings = widget.settings;
  PermissionSnapshot? _permissions;
  bool _busy = false;

  bool get _isWeb => kIsWeb;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final snapshot = await widget.locationService.checkPermissions();
    if (!mounted) return;
    setState(() => _permissions = snapshot);
    if (snapshot.alwaysGranted && !_settings.backgroundLocationEnabled) {
      _saveBackground(true);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestForeground() async {
    if (_isWeb) return;
    final serviceEnabled = _permissions?.locationServiceEnabled ?? true;
    if (!serviceEnabled) {
      await widget.locationService.openLocationSettings();
      return;
    }
    final permission = await widget.locationService
        .requestForegroundPermission();
    if (permission == LocationPermission.always) {
      _saveBackground(true);
    }
  }

  Future<void> _requestBackground() async {
    if (_isWeb) return;
    final granted = await widget.locationService.requestBackgroundPermission();
    if (granted) {
      _saveBackground(true);
      return;
    }
    if (!mounted) return;
    await _showBackgroundInstructions();
  }

  Future<void> _showBackgroundInstructions() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Как разрешить фоном'),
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

  Future<void> _requestNotifications() async {
    if (_isWeb) return;
    await widget.locationService.requestNotificationPermission();
  }

  void _saveBackground(bool enabled) {
    if (_settings.backgroundLocationEnabled == enabled) return;
    final next = _settings.copyWith(backgroundLocationEnabled: enabled);
    setState(() => _settings = next);
    widget.onSettingsChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final permissions = _permissions;
    final foregroundGranted = permissions?.foregroundGranted ?? false;
    final alwaysGranted = permissions?.alwaysGranted ?? false;
    final notificationsGranted = permissions?.notificationsGranted ?? false;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.explore_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Чтобы карта открывалась сама',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Спотмап открывает пройденные зоны, когда вы гуляете по городу. '
              'Чтобы это работало и с свёрнутым приложением, нужна геолокация '
              '«Всегда».',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_isWeb) ...[
              const SizedBox(height: 14),
              _NoteCard(
                text:
                    'На web фоновая геолокация и уведомления недоступны — '
                    'картой можно пользоваться и без них.',
              ),
            ],
            const SizedBox(height: 14),
            _PermissionCard(
              icon: Icons.my_location,
              title: 'Геолокация',
              subtitle: foregroundGranted
                  ? 'Доступ есть. Можно открывать пройденные зоны.'
                  : 'Нужна, чтобы отмечать места и открывать зоны по GPS.',
              actionLabel: foregroundGranted ? 'Разрешено' : 'Разрешить',
              actionEnabled: !_busy && !_isWeb && !foregroundGranted,
              onAction: () => _run(_requestForeground),
            ),
            const SizedBox(height: 10),
            _PermissionCard(
              icon: Icons.location_on_outlined,
              title: 'Фоновая геолокация',
              subtitle: alwaysGranted
                  ? 'Включена. Зоны открываются, даже когда приложение свёрнуто.'
                  : 'Выберите «Разрешить всегда» в настройках. На Android '
                        'появится постоянное уведомление — это требование системы.',
              actionLabel: alwaysGranted ? 'Включена' : 'Разрешить всегда',
              actionEnabled: !_busy && !_isWeb && !alwaysGranted,
              onAction: alwaysGranted
                  ? null
                  : () => _run(
                      foregroundGranted
                          ? _requestBackground
                          : _requestForeground,
                    ),
            ),
            const SizedBox(height: 10),
            _PermissionCard(
              icon: Icons.notifications_none,
              title: 'Уведомления',
              subtitle: notificationsGranted
                  ? 'Включены: факты о местах, прогресс и «ты проходил рядом».'
                  : 'Факты о местах, прогресс и напоминания. Полностью офлайн.',
              actionLabel: notificationsGranted ? 'Включены' : 'Включить',
              actionEnabled: !_busy && !_isWeb && !notificationsGranted,
              onAction: () => _run(_requestNotifications),
            ),
            const SizedBox(height: 16),
            Text(
              'Позже всё это можно изменить в настройках. Если отказаться, '
              'приложение продолжит работать, но зоны будут открываться '
              'только при открытом Спотмапе.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : widget.onClose,
                    child: const Text('Позже'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : widget.onClose,
                    child: const Text('Готово'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.actionEnabled,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final bool actionEnabled;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (onAction != null) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: actionEnabled ? onAction : null,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(actionLabel),
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  Text(
                    actionLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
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

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: theme.textTheme.bodySmall),
    );
  }
}
