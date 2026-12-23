import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/spot.dart';
import '../models/walking_route.dart';
import '../services/map_tile_cache.dart';

/// Карта и список остановок заранее подготовленного маршрута.
class RouteDetailsScreen extends StatefulWidget {
  const RouteDetailsScreen({
    super.key,
    required this.route,
    required this.spotsById,
    required this.visitedIds,
    this.tileCache,
  });

  final WalkingRoute route;
  final Map<String, Spot> spotsById;
  final Set<String> visitedIds;
  final MapTileCache? tileCache;

  @override
  State<RouteDetailsScreen> createState() => _RouteDetailsScreenState();
}

class _RouteDetailsScreenState extends State<RouteDetailsScreen> {
  final _mapController = MapController();

  List<Spot> get _stops => [
    for (final id in widget.route.spotIds) ?widget.spotsById[id],
  ];

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final route = widget.route;
    final stops = _stops;
    final points = route.polyline.isNotEmpty
        ? route.polyline
        : stops.map((spot) => spot.point).toList();
    final bounds = points.length > 1 ? LatLngBounds.fromPoints(points) : null;
    final visitedCount = stops
        .where((spot) => widget.visitedIds.contains(spot.id))
        .length;

    return Scaffold(
      appBar: AppBar(title: Text(route.title)),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: points.isNotEmpty
                    ? points.first
                    : const LatLng(56.8528, 53.2115),
                initialZoom: 14,
                initialCameraFit: bounds == null
                    ? null
                    : CameraFit.bounds(
                        bounds: bounds,
                        padding: const EdgeInsets.all(48),
                      ),
                minZoom: 10,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.spotmap',
                  maxZoom: 19,
                  tileProvider: widget.tileCache?.tileProvider,
                ),
                if (route.polyline.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: route.polyline,
                        strokeWidth: 4,
                        color: theme.colorScheme.primary,
                        borderStrokeWidth: 1.5,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    for (var index = 0; index < stops.length; index++)
                      _stopMarker(
                        context,
                        stops[index],
                        index,
                        widget.visitedIds.contains(stops[index].id),
                      ),
                  ],
                ),
                SimpleAttributionWidget(
                  source: const Text('OpenStreetMap contributors'),
                  alignment: Alignment.bottomLeft,
                ),
              ],
            ),
          ),
          Container(
            height: 280,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                top: BorderSide(color: theme.dividerColor, width: 0.5),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      route.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      '${route.distanceKm.toStringAsFixed(1)} км · '
                      '${route.durationLabel} · '
                      'открыто $visitedCount из ${stops.length}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: stops.length,
                      itemBuilder: (context, index) {
                        final spot = stops[index];
                        final visited = widget.visitedIds.contains(spot.id);
                        return ListTile(
                          dense: true,
                          onTap: () => _mapController.move(spot.point, 16),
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
          ),
        ],
      ),
    );
  }

  Marker _stopMarker(BuildContext context, Spot spot, int index, bool visited) {
    final color = visited ? const Color(0xFF2E7D32) : spot.category.color;
    return Marker(
      point: spot.point,
      width: 34,
      height: 34,
      child: GestureDetector(
        onTap: () => _mapController.move(spot.point, 17),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 5),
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
}
