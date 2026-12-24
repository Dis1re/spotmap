import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../data/achievements_store.dart';
import '../data/app_settings.dart';
import '../data/explored_zones_grid.dart';
import '../data/explored_zones_store.dart';
import '../data/nearby_store.dart';
import '../data/spot_details_store.dart';
import '../data/spot_location_store.dart';
import '../data/spot_notes_store.dart';
import '../data/spots_refresh_store.dart';
import '../data/spots_repository.dart';
import '../data/step_tracker.dart';
import '../data/visited_spots_store.dart';
import '../models/achievement.dart';
import '../models/spot.dart';
import '../models/spot_category.dart';
import '../models/spot_details.dart';
import '../models/walking_route.dart';
import '../services/location_service.dart';
import '../services/map_tile_cache.dart';
import '../services/notification_service.dart';
import '../services/progress_export_service.dart';
import '../utils/formatters.dart';
import '../widgets/category_filter_bar.dart';
import '../widgets/explored_zones_layer.dart';
import '../widgets/offline_map_sheet.dart';
import '../widgets/onboarding_sheet.dart';
import '../widgets/spot_cluster_layer.dart';
import '../widgets/spot_details_sheet.dart';
import 'achievements_screen.dart';
import 'location_picker_screen.dart';
import 'my_map_screen.dart';
import 'nearby_screen.dart';
import 'routes_screen.dart';
import 'settings_screen.dart';
import 'spots_list_screen.dart';

enum _MapAction {
  nearby,
  achievements,
  myMap,
  routes,
  randomSpot,
  settings,
  refresh,
  toggleZones,
  offlineMap,
}

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.tileCache,
    required this.settings,
    required this.onSettingsChanged,
  });

  final MapTileCache? tileCache;
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const _izhevskCenter = LatLng(56.8528, 53.2115);

  final _mapController = MapController();
  final _spotsRepository = SpotsRepository();
  final _spotsRefreshStore = SpotsRefreshStore();
  final _visitedStore = VisitedSpotsStore();
  final _locationService = LocationService();
  final _exploredZonesStore = ExploredZonesStore();
  final _achievementsStore = AchievementsStore();
  final _locationStore = SpotLocationStore();
  final _detailsStore = SpotDetailsStore();
  final _nearbyStore = NearbyStore();
  final _stepTracker = StepTracker();

  List<Spot> _spots = const [];
  Set<String> _visitedIds = <String>{};
  Set<String> _exploredZones = <String>{};
  Map<String, LatLng> _locationOverrides = <String, LatLng>{};
  Map<String, SpotDetails> _spotDetails = const {};
  NearbyCandidate? _nearbyCandidate;
  String? _lastNearbySpotId;
  Set<String> _announcedAchievements = <String>{};
  int _zonesVersion = 0;
  SpotCategory? _filter;
  String? _selectedSpotId;
  WalkingRoute? _activeRoute;

  Position? _position;
  StreamSubscription<Position>? _positionSubscription;

  bool _loading = true;
  bool _refreshing = false;
  bool _locating = false;
  bool _showZones = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    NotificationService.pendingSpotId.addListener(_handlePendingNotification);
    unawaited(_bootstrap());
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.backgroundLocationEnabled !=
        widget.settings.backgroundLocationEnabled) {
      unawaited(_restartPositionStream());
    }
    if (_notificationsChanged(oldWidget.settings, widget.settings)) {
      unawaited(_scheduleNotifications());
    }
  }

  @override
  void dispose() {
    NotificationService.pendingSpotId.removeListener(
      _handlePendingNotification,
    );
    _positionSubscription?.cancel();
    unawaited(_stepTracker.save());
    _spotsRepository.dispose();
    _mapController.dispose();
    super.dispose();
  }

  bool _notificationsChanged(AppSettings a, AppSettings b) {
    return a.notificationsEnabled != b.notificationsEnabled ||
        a.notificationHour != b.notificationHour ||
        a.notificationMinute != b.notificationMinute ||
        a.notifyFacts != b.notifyFacts ||
        a.notifyProgress != b.notifyProgress ||
        a.notifyNearby != b.notifyNearby ||
        a.notifyAchievements != b.notifyAchievements ||
        a.notifyRoutes != b.notifyRoutes;
  }

  Future<void> _restartPositionStream() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    if (!mounted || _position == null) return;
    await _listenToPosition();
  }

  Future<void> _scheduleNotifications() async {
    await NotificationService.instance.scheduleDaily(
      settings: widget.settings,
      spots: _spots,
      details: _spotDetails,
      visitedIds: _visitedIds,
      exploredZones: _exploredZones.length,
      nearby: _nearbyCandidate,
    );
  }

  Future<void> _maybeShowOnboardingThenStartLocation() async {
    if (!widget.settings.onboardingSeen && mounted) {
      await _showOnboarding();
    }
    if (!mounted) return;
    await _startLocation(showErrors: widget.settings.onboardingSeen);
  }

  Future<void> _showOnboarding() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      isDismissible: false,
      builder: (_) => OnboardingSheet(
        settings: widget.settings,
        locationService: _locationService,
        onSettingsChanged: widget.onSettingsChanged,
        onClose: () => Navigator.of(context).pop(),
      ),
    );
    if (!mounted) return;
    if (!widget.settings.onboardingSeen) {
      widget.onSettingsChanged(widget.settings.copyWith(onboardingSeen: true));
    }
    await _scheduleNotifications();
  }

  void _handlePendingNotification() {
    final id = NotificationService.pendingSpotId.value;
    if (id == null || _spots.isEmpty || !mounted) return;
    NotificationService.pendingSpotId.value = null;

    Spot? spot;
    for (final item in _spots) {
      if (item.id == id) {
        spot = item;
        break;
      }
    }
    if (spot == null) return;

    final target = spot;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.move(target.point, 16);
      unawaited(_openSpot(target));
    });
  }

  Future<void> _bootstrap() async {
    if (_loadError != null) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }

    try {
      final rawSpots = await _spotsRepository.loadSnapshot();
      final locationOverrides = await _locationStore.load();
      final spots = _applyLocationOverrides(rawSpots, locationOverrides);
      final visited = await _visitedStore.load();
      final exploredZones = await _exploredZonesStore.load();
      final announced = await _achievementsStore.load();
      final details = await _detailsStore.load();
      final nearby = await _nearbyStore.load();
      await _stepTracker.load();

      // Достижения, открытые до этого запуска, не показываем как новые.
      final unlockedNow = buildAchievements(
        spots: spots,
        visitedIds: visited,
        exploredZones: exploredZones.length,
      ).where((achievement) => achievement.isUnlocked).map((item) => item.id);
      final announcedWithCurrent = {...announced, ...unlockedNow};
      await _achievementsStore.save(announcedWithCurrent);

      if (!mounted) return;

      _exploredZones = exploredZones;
      _locationOverrides = locationOverrides;
      _spotDetails = details;
      _nearbyCandidate = nearby;
      _lastNearbySpotId = nearby?.spotId;
      _announcedAchievements = announcedWithCurrent;

      setState(() {
        _spots = spots;
        _visitedIds = visited;
        _loading = false;
      });

      unawaited(_refreshSpotsIfStale());
      unawaited(_scheduleNotifications());
      unawaited(_maybeShowOnboardingThenStartLocation());
      _handlePendingNotification();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Не удалось открыть сохранённые места: $error';
      });
    }
  }

  List<Spot> get _routeStops {
    final route = _activeRoute;
    if (route == null) return const [];
    final byId = {for (final spot in _spots) spot.id: spot};
    return [for (final id in route.spotIds) ?byId[id]];
  }

  List<Spot> get _visibleSpots {
    if (_activeRoute != null) return _routeStops;
    final filter = _filter;
    if (filter == null) return _spots;
    return _spots.where((spot) => spot.category == filter).toList();
  }

  int _routeVisitedCount(List<Spot> stops) {
    return stops.where((spot) => _visitedIds.contains(spot.id)).length;
  }

  List<SpotCategory> get _availableCategories {
    return SpotCategory.values
        .where((category) => _spots.any((spot) => spot.category == category))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visibleSpots = _visibleSpots;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final activeRoute = _activeRoute;
    final routeStops = activeRoute == null ? const <Spot>[] : _routeStops;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: compact ? 8 : 16,
        title: SizedBox(
          width: compact ? 170 : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                compact ? 'Спотмап' : 'Спотмап · Ижевск',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                activeRoute != null
                    ? 'Маршрут · ${_routeVisitedCount(routeStops)} из '
                          '${routeStops.length} мест'
                    : _spots.isEmpty
                    ? 'Загружаем места…'
                    : 'Открыто ${_visitedIds.length} из ${_spots.length} · '
                          '${stepsLabel(_stepTracker.steps)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: activeRoute != null
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: activeRoute != null ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Список всех мест',
            onPressed: _openSpotsList,
            icon: const Icon(Icons.list_alt),
          ),
          if (compact)
            IconButton(
              tooltip: 'Моя карта',
              onPressed: _openMyMap,
              icon: const Icon(Icons.explore_outlined),
            )
          else
            TextButton.icon(
              onPressed: _openMyMap,
              icon: const Icon(Icons.explore_outlined, size: 18),
              label: const Text('Моя карта'),
            ),
          if (!compact)
            IconButton(
              tooltip: 'Что рядом',
              onPressed: _openNearby,
              icon: const Icon(Icons.near_me_outlined),
            ),
          if (!compact)
            IconButton(
              tooltip: 'Достижения',
              onPressed: _openAchievements,
              icon: const Icon(Icons.emoji_events_outlined),
            ),
          PopupMenuButton<_MapAction>(
            tooltip: 'Ещё',
            onSelected: _onMenuAction,
            itemBuilder: (context) => [
              if (compact)
                const PopupMenuItem(
                  value: _MapAction.nearby,
                  child: _MenuRow(
                    icon: Icons.near_me_outlined,
                    label: 'Что рядом',
                  ),
                ),
              if (compact)
                const PopupMenuItem(
                  value: _MapAction.achievements,
                  child: _MenuRow(
                    icon: Icons.emoji_events_outlined,
                    label: 'Достижения',
                  ),
                ),
              const PopupMenuItem(
                value: _MapAction.myMap,
                child: _MenuRow(
                  icon: Icons.explore_outlined,
                  label: 'Моя карта',
                ),
              ),
              const PopupMenuItem(
                value: _MapAction.routes,
                child: _MenuRow(icon: Icons.route_outlined, label: 'Маршруты'),
              ),
              const PopupMenuItem(
                value: _MapAction.randomSpot,
                child: _MenuRow(
                  icon: Icons.casino_outlined,
                  label: 'Случайное место',
                ),
              ),
              const PopupMenuItem(
                value: _MapAction.settings,
                child: _MenuRow(
                  icon: Icons.settings_outlined,
                  label: 'Настройки',
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: _MapAction.refresh,
                enabled: !_refreshing,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _refreshing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    const SizedBox(width: 12),
                    const Text('Обновить места из OSM'),
                  ],
                ),
              ),
              CheckedPopupMenuItem(
                value: _MapAction.toggleZones,
                checked: _showZones,
                child: const _MenuRow(
                  icon: Icons.grid_view_outlined,
                  label: 'Пройденные зоны',
                ),
              ),
              const PopupMenuItem(
                value: _MapAction.offlineMap,
                child: _MenuRow(
                  icon: Icons.offline_pin_outlined,
                  label: 'Офлайн-карта',
                ),
              ),
            ],
          ),
        ],
        bottom: activeRoute == null
            ? PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Material(
                  color: theme.colorScheme.surface,
                  child: CategoryFilterBar(
                    selected: _filter,
                    categories: _availableCategories,
                    onSelected: (category) {
                      setState(() => _filter = category);
                    },
                  ),
                ),
              )
            : null,
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _izhevskCenter,
              initialZoom: 13.2,
              minZoom: 10,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onTap: (_, _) {
                if (_selectedSpotId != null) {
                  setState(() => _selectedSpotId = null);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.spotmap',
                maxZoom: 19,
                tileProvider: widget.tileCache?.tileProvider,
              ),
              if (_showZones && activeRoute == null)
                ExploredZonesLayer(
                  exploredZones: _exploredZones,
                  version: _zonesVersion,
                ),
              if (activeRoute != null && activeRoute.polyline.length > 1)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: activeRoute.polyline,
                      strokeWidth: 5,
                      color: theme.colorScheme.primary,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                  ],
                ),
              if (_position != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: LatLng(_position!.latitude, _position!.longitude),
                      radius: _position!.accuracy,
                      useRadiusInMeter: true,
                      color: Colors.blue.withAlpha(28),
                      borderColor: Colors.blue.withAlpha(90),
                      borderStrokeWidth: 1,
                    ),
                  ],
                ),
              if (activeRoute != null)
                MarkerLayer(
                  markers: [
                    for (var index = 0; index < routeStops.length; index++)
                      _routeStopMarker(
                        context,
                        routeStops[index],
                        index,
                        _visitedIds.contains(routeStops[index].id),
                      ),
                  ],
                )
              else
                SpotClusterLayer(
                  spots: visibleSpots,
                  visitedIds: _visitedIds,
                  selectedSpotId: _selectedSpotId,
                  onSpotTap: (spot) => unawaited(_openSpot(spot)),
                  onClusterTap: (center, zoom) {
                    _mapController.move(center, zoom);
                  },
                ),
              if (_position != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(_position!.latitude, _position!.longitude),
                      width: 26,
                      height: 26,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1565C0),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Color(0x44000000), blurRadius: 8),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              SimpleAttributionWidget(
                source: const Text('OpenStreetMap contributors'),
                alignment: Alignment.bottomLeft,
              ),
            ],
          ),
          if (_loading)
            const Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 14),
                      Text('Загружаем места Ижевска…'),
                    ],
                  ),
                ),
              ),
            ),
          if (_loadError != null)
            Center(
              child: Card(
                margin: const EdgeInsets.all(24),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 36),
                      const SizedBox(height: 12),
                      Text(_loadError!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _bootstrap,
                        child: const Text('Попробовать снова'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_refreshing)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (activeRoute != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: SafeArea(
                top: false,
                child: _RoutePanel(
                  route: activeRoute,
                  visited: _routeVisitedCount(routeStops),
                  total: routeStops.length,
                  onStops: () => _showRouteStops(activeRoute),
                  onWhereAmI: _goToMe,
                  onDisable: _clearRoute,
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: activeRoute != null
          ? null
          : FloatingActionButton(
              onPressed: _locating ? null : _goToMe,
              tooltip: 'Где я',
              child: _locating
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _position == null
                          ? Icons.location_searching
                          : Icons.my_location,
                    ),
            ),
    );
  }

  Marker _routeStopMarker(
    BuildContext context,
    Spot spot,
    int index,
    bool visited,
  ) {
    final theme = Theme.of(context);
    final color = visited ? const Color(0xFF2E7D32) : spot.category.color;
    return Marker(
      point: spot.point,
      width: 38,
      height: 38,
      child: GestureDetector(
        onTap: () => unawaited(_openRouteStop(spot)),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: _selectedSpotId == spot.id
                  ? theme.colorScheme.primary
                  : Colors.white,
              width: _selectedSpotId == spot.id ? 3 : 2,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x44000000), blurRadius: 5),
            ],
          ),
          child: Text(
            '${index + 1}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openRouteStop(Spot spot) async {
    _mapController.move(spot.point, 17);
    await _openSpot(spot);
  }

  Future<void> _showRouteStops(WalkingRoute route) async {
    final stops = _routeStops;
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.68,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    route.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${stops.length} остановок · '
                    '${route.distanceKm.toStringAsFixed(1)} км · '
                    '${route.durationLabel} · отмечено '
                    '${_routeVisitedCount(stops)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                itemCount: stops.length,
                itemBuilder: (context, index) {
                  final spot = stops[index];
                  final visited = _visitedIds.contains(spot.id);
                  return ListTile(
                    dense: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_openRouteStop(spot));
                    },
                    leading: CircleAvatar(
                      radius: 15,
                      backgroundColor: visited
                          ? const Color(0xFF2E7D32)
                          : spot.category.color,
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    title: Text(
                      spot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      visited
                          ? '${spot.category.label} · посещено'
                          : spot.category.label,
                    ),
                    trailing: Icon(
                      visited ? Icons.check_circle : Icons.chevron_right,
                      color: visited
                          ? const Color(0xFF2E7D32)
                          : theme.colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _activateRoute(WalkingRoute route) {
    setState(() {
      _activeRoute = route;
      _selectedSpotId = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fitRoute(route);
    });
  }

  void _fitRoute(WalkingRoute route) {
    final stops = _routeStops;
    final points = route.polyline.isNotEmpty
        ? route.polyline
        : stops.map((spot) => spot.point).toList();
    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 16);
      return;
    }
    final bounds = LatLngBounds.fromPoints(points);
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.fromLTRB(36, 36, 36, 190),
      ),
    );
  }

  void _clearRoute() {
    if (_activeRoute == null) return;
    setState(() {
      _activeRoute = null;
      _selectedSpotId = null;
    });
    _showMessage('Режим маршрута отключён');
  }

  void _onMenuAction(_MapAction action) {
    switch (action) {
      case _MapAction.nearby:
        unawaited(_openNearby());
      case _MapAction.achievements:
        unawaited(_openAchievements());
      case _MapAction.myMap:
        unawaited(_openMyMap());
      case _MapAction.routes:
        unawaited(_openRoutes());
      case _MapAction.randomSpot:
        unawaited(_openRandomSpot());
      case _MapAction.settings:
        unawaited(_openSettings());
      case _MapAction.refresh:
        unawaited(_refreshSpots(silent: false));
      case _MapAction.toggleZones:
        setState(() => _showZones = !_showZones);
      case _MapAction.offlineMap:
        unawaited(_openOfflineMap());
    }
  }

  double? _distanceTo(Spot spot) {
    final position = _position;
    if (position == null) return null;
    return Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      spot.lat,
      spot.lon,
    );
  }

  Future<void> _openSpot(Spot spot) async {
    final distance = _distanceTo(spot);
    setState(() => _selectedSpotId = spot.id);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        var visited = _visitedIds.contains(spot.id);

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SpotDetailsSheet(
              spot: spot,
              distanceMeters: distance,
              visited: visited,
              hasCustomLocation: _locationOverrides.containsKey(spot.id),
              details: _spotDetails[spot.id],
              onToggleVisited: () async {
                await _toggleVisited(spot);
                if (context.mounted) {
                  setSheetState(() {
                    visited = _visitedIds.contains(spot.id);
                  });
                }
              },
              onCorrectLocation: () {
                unawaited(_correctSpotLocation(spot));
              },
            );
          },
        );
      },
    );

    if (mounted) {
      setState(() => _selectedSpotId = null);
    }
  }

  Future<void> _correctSpotLocation(Spot spot) async {
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) =>
            LocationPickerScreen(spot: spot, tileCache: widget.tileCache),
      ),
    );

    if (!mounted) return;
    if (point == null) {
      await _openSpot(spot);
      return;
    }

    final updated = spot.copyWith(lat: point.latitude, lon: point.longitude);

    _locationOverrides[spot.id] = point;
    setState(() {
      _spots = [for (final item in _spots) item.id == spot.id ? updated : item];
    });

    await _locationStore.save(_locationOverrides);
    if (!mounted) return;

    _mapController.move(point, 17);
    _showMessage('Положение обновлено: ${spot.name}');
    await _openSpot(updated);
  }

  List<Spot> _applyLocationOverrides(
    List<Spot> spots,
    Map<String, LatLng> overrides,
  ) {
    if (overrides.isEmpty) return spots;

    return spots.map((spot) {
      final point = overrides[spot.id];
      if (point == null) return spot;
      return spot.copyWith(lat: point.latitude, lon: point.longitude);
    }).toList();
  }

  Future<void> _toggleVisited(Spot spot) async {
    final nowVisited = !_visitedIds.contains(spot.id);

    setState(() {
      if (nowVisited) {
        _visitedIds.add(spot.id);
      } else {
        _visitedIds.remove(spot.id);
      }
    });

    await _visitedStore.save(_visitedIds);
    if (nowVisited && _nearbyCandidate?.spotId == spot.id) {
      _nearbyCandidate = null;
      _lastNearbySpotId = null;
      unawaited(_nearbyStore.clear());
    }
    await _scheduleNotifications();
    final newAchievements = await _takeNewAchievements();

    if (!mounted) return;
    final message = nowVisited
        ? 'Отмечено: ${spot.name}'
        : 'Отметка снята: ${spot.name}';
    _showMessage(
      newAchievements.isEmpty
          ? message
          : '$message · Достижение: ${_achievementNames(newAchievements)}',
    );
  }

  Future<void> _refreshSpotsIfStale() async {
    if (!await _spotsRefreshStore.isStale()) return;
    await _refreshSpots(silent: true);
  }

  Future<void> _refreshSpots({required bool silent}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);

    try {
      final fresh = await _spotsRepository.fetchFresh();
      if (!mounted) return;
      final spots = _applyLocationOverrides(fresh, _locationOverrides);
      setState(() {
        _spots = spots;
        _loadError = null;
      });
      unawaited(_spotsRefreshStore.markRefreshed());
      unawaited(_scheduleNotifications());
      if (!silent) {
        _showMessage('Загружено ${spots.length} мест из OpenStreetMap');
      }
    } on SpotsLoadException catch (error) {
      if (!mounted) return;
      if (!silent) {
        _showMessage(
          'Не удалось обновить: ${error.message}. '
          'Показаны сохранённые места.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      if (!silent) {
        _showMessage('Не удалось обновить данные: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _startLocation({required bool showErrors}) async {
    if (_locating) return;
    setState(() => _locating = true);

    try {
      final position = await _locationService.getCurrentPosition();
      if (!mounted) return;

      setState(() => _locating = false);
      _applyPosition(position);
      await _listenToPosition();
    } on LocationException catch (error) {
      if (!mounted) return;
      setState(() => _locating = false);
      if (showErrors) {
        _showMessage(
          error.message,
          action: kIsWeb
              ? null
              : SnackBarAction(
                  label: 'Настройки',
                  onPressed: () {
                    unawaited(Geolocator.openAppSettings());
                  },
                ),
        );
      }
    }
  }

  Future<void> _listenToPosition() async {
    if (_positionSubscription != null) return;

    var background = false;
    if (!kIsWeb && widget.settings.backgroundLocationEnabled) {
      final permissions = await _locationService.checkPermissions();
      background = permissions.alwaysGranted;
    }
    if (!mounted || _positionSubscription != null) return;

    _positionSubscription = _locationService
        .positionStream(background: background)
        .listen(
          (position) {
            if (!mounted) return;
            _applyPosition(position);
          },
          onError: (_) {
            if (!mounted) return;
            _showMessage('Не удалось обновить геопозицию');
          },
        );
  }

  void _applyPosition(Position position) {
    final previous = _position;
    final previousZonesVersion = _zonesVersion;

    _clearZoneAt(position);
    _detectNearbySpot(position);
    _stepTracker.addPosition(position.latitude, position.longitude);

    if (!mounted) return;

    // Не перестраиваем всю карту из-за каждого GPS-тика: обновляем экран,
    // только когда пользователь заметно сдвинулся, изменилась точность
    // или открылась новая зона.
    final moved =
        previous == null ||
        Geolocator.distanceBetween(
              previous.latitude,
              previous.longitude,
              position.latitude,
              position.longitude,
            ) >=
            2;
    final accuracyChanged =
        previous != null && (previous.accuracy - position.accuracy).abs() >= 20;

    if (!moved && !accuracyChanged && previousZonesVersion == _zonesVersion) {
      return;
    }

    setState(() => _position = position);
  }

  void _clearZoneAt(Position position) {
    final zone = ExploredZonesGrid.zoneFor(
      position.latitude,
      position.longitude,
    );
    if (zone == null || _exploredZones.contains(zone.key)) return;

    _exploredZones.add(zone.key);
    _zonesVersion++;
    unawaited(_exploredZonesStore.save(_exploredZones));
    unawaited(_announceNewAchievements());
  }

  void _detectNearbySpot(Position position) {
    if (_spots.isEmpty || !widget.settings.notifyNearby) return;

    Spot? nearest;
    var nearestDistance = 150.0;
    for (final spot in _spots) {
      if (_visitedIds.contains(spot.id)) continue;
      final distance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        spot.lat,
        spot.lon,
      );
      if (distance <= nearestDistance) {
        nearestDistance = distance;
        nearest = spot;
      }
    }

    if (nearest == null || nearest.id == _lastNearbySpotId) return;
    final candidate = NearbyCandidate(
      spotId: nearest.id,
      detectedAt: DateTime.now(),
    );
    _lastNearbySpotId = nearest.id;
    _nearbyCandidate = candidate;
    unawaited(_nearbyStore.save(candidate));
    unawaited(_scheduleNotifications());
  }

  Future<List<Achievement>> _takeNewAchievements() async {
    final newOnes =
        buildAchievements(
              spots: _spots,
              visitedIds: _visitedIds,
              exploredZones: _exploredZones.length,
            )
            .where(
              (achievement) =>
                  achievement.isUnlocked &&
                  !_announcedAchievements.contains(achievement.id),
            )
            .toList(growable: false);

    if (newOnes.isEmpty) return const <Achievement>[];

    _announcedAchievements.addAll(newOnes.map((item) => item.id));
    await _achievementsStore.save(_announcedAchievements);
    return newOnes;
  }

  Future<void> _announceNewAchievements() async {
    final newOnes = await _takeNewAchievements();
    if (newOnes.isEmpty || !mounted) return;
    _showMessage('Достижение: ${_achievementNames(newOnes)}');
  }

  String _achievementNames(List<Achievement> achievements) {
    return achievements.map((item) => '«${item.title}»').join(', ');
  }

  Future<void> _openSpotsList() async {
    final selected = await Navigator.of(context).push<Spot>(
      MaterialPageRoute(
        builder: (_) => SpotsListScreen(
          spots: _spots,
          visitedIds: Set<String>.of(_visitedIds),
          position: _position,
        ),
      ),
    );

    if (selected == null || !mounted) return;

    _mapController.move(selected.point, 16);
    await _openSpot(selected);
  }

  Future<void> _openNearby() async {
    if (_position == null) {
      await _startLocation(showErrors: true);
    }

    final position = _position;
    if (!mounted || position == null) return;

    final selected = await Navigator.of(context).push<Spot>(
      MaterialPageRoute(
        builder: (_) => NearbyScreen(
          spots: _spots,
          visitedIds: Set<String>.of(_visitedIds),
          position: LatLng(position.latitude, position.longitude),
        ),
      ),
    );

    if (selected == null || !mounted) return;

    _mapController.move(selected.point, 16);
    await _openSpot(selected);
  }

  Future<void> _openAchievements() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AchievementsScreen(
          spots: _spots,
          visitedIds: Set<String>.of(_visitedIds),
          exploredZones: _exploredZones.length,
        ),
      ),
    );
  }

  Future<void> _openMyMap() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MyMapScreen(
          spots: _spots,
          visitedIds: Set<String>.of(_visitedIds),
          exploredZones: _exploredZones.length,
          totalZones: ExploredZonesGrid.allZones().length,
          stepsToday: _stepTracker.steps,
        ),
      ),
    );
  }

  Future<void> _openRoutes() async {
    final selected = await Navigator.of(context).push<WalkingRoute>(
      MaterialPageRoute(
        builder: (_) => RoutesScreen(
          spots: _spots,
          visitedIds: Set<String>.of(_visitedIds),
          activeRouteId: _activeRoute?.id,
        ),
      ),
    );
    if (selected == null || !mounted) return;
    _activateRoute(selected);
  }

  Future<void> _openRandomSpot() async {
    if (_spots.isEmpty) {
      _showMessage('На карте пока нет мест.');
      return;
    }
    final unvisited = _visibleSpots
        .where((spot) => !_visitedIds.contains(spot.id))
        .toList(growable: false);
    final pool = unvisited.isNotEmpty ? unvisited : _visibleSpots;
    if (pool.isEmpty) {
      _showMessage('В этой категории пока нет мест.');
      return;
    }
    final spot = pool[Random().nextInt(pool.length)];
    if (unvisited.isEmpty) {
      _showMessage(
        'Все места в этой подборке уже посещены — показываю случайное.',
      );
    }
    _mapController.move(spot.point, 16);
    await _openSpot(spot);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
          locationService: _locationService,
          tileCache: widget.tileCache,
          onExport: _exportProgress,
          onImport: _importProgress,
        ),
      ),
    );
  }

  Future<String?> _exportProgress() async {
    try {
      final notes = await SpotNotesStore.loadAll();
      final backup = ProgressExportService.buildBackup(
        visitedIds: _visitedIds,
        exploredZones: _exploredZones,
        locationOverrides: _locationOverrides,
        announcedAchievements: _announcedAchievements,
        settings: widget.settings,
        notes: notes,
      );
      await ProgressExportService.shareBackup(backup);
      return 'Резервная копия подготовлена.';
    } catch (error) {
      return 'Не удалось экспортировать: $error';
    }
  }

  Future<String?> _importProgress() async {
    try {
      final data = await ProgressExportService.pickBackup();
      if (data == null) return null;

      final version = data['version'];
      if (version is! num ||
          version.toInt() != ProgressExportService.backupVersion) {
        return 'Неподдерживаемая версия файла.';
      }

      final importedVisited = ProgressExportService.readStringSet(
        data,
        'visitedIds',
      );
      final importedZones = ProgressExportService.readStringSet(
        data,
        'exploredZones',
      );
      final importedOverrides = ProgressExportService.readLocationOverrides(
        data,
      );
      final importedAnnounced = ProgressExportService.readStringSet(
        data,
        'announcedAchievements',
      );
      final importedSettings = ProgressExportService.readSettings(
        widget.settings,
        data,
      );
      final importedNotes = ProgressExportService.readNotes(data);

      await SpotNotesStore.merge(importedNotes);
      await _visitedStore.save({..._visitedIds, ...importedVisited});
      await _exploredZonesStore.save({..._exploredZones, ...importedZones});
      _locationOverrides = {..._locationOverrides, ...importedOverrides};
      await _locationStore.save(_locationOverrides);
      _announcedAchievements.addAll(importedAnnounced);
      await _achievementsStore.save(_announcedAchievements);

      if (importedSettings != null) {
        widget.onSettingsChanged(importedSettings);
      }

      if (!mounted) return 'Импорт завершён.';
      setState(() {
        _visitedIds = {..._visitedIds, ...importedVisited};
        _exploredZones = {..._exploredZones, ...importedZones};
        _zonesVersion++;
        _spots = _applyLocationOverrides(_spots, _locationOverrides);
      });

      await _scheduleNotifications();
      return 'Импортировано: ${importedVisited.length} мест, '
          '${importedZones.length} зон, ${importedNotes.length} заметок.';
    } catch (error) {
      return 'Не удалось импортировать: $error';
    }
  }

  Future<void> _openOfflineMap() async {
    final cache = widget.tileCache;
    if (cache == null) {
      _showMessage('Кэш карты недоступен на этом устройстве.');
      return;
    }

    final camera = _mapController.camera;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => OfflineMapSheet(
        cache: cache,
        bounds: camera.visibleBounds,
        zoom: camera.zoom,
      ),
    );
  }

  Future<void> _goToMe() async {
    final position = _position;
    if (position == null) {
      await _startLocation(showErrors: true);
      final newPosition = _position;
      if (newPosition != null) {
        _mapController.move(
          LatLng(newPosition.latitude, newPosition.longitude),
          16,
        );
      }
      return;
    }

    _mapController.move(LatLng(position.latitude, position.longitude), 16);
  }

  void _showMessage(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: action,
          duration: const Duration(seconds: 4),
        ),
      );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon), const SizedBox(width: 12), Text(label)],
    );
  }
}

class _RoutePanel extends StatelessWidget {
  const _RoutePanel({
    required this.route,
    required this.visited,
    required this.total,
    required this.onStops,
    required this.onWhereAmI,
    required this.onDisable,
  });

  final WalkingRoute route;
  final int visited;
  final int total;
  final VoidCallback onStops;
  final VoidCallback onWhereAmI;
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 6,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.route, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        route.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${route.distanceKm.toStringAsFixed(1)} км · '
                        '${route.durationLabel} · отмечено $visited из $total',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onDisable,
                  child: const Text('Отключить'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onStops,
                    icon: const Icon(Icons.format_list_numbered, size: 18),
                    label: Text('Остановки ($total)'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onWhereAmI,
                  icon: const Icon(Icons.my_location, size: 18),
                  label: const Text('Где я'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
