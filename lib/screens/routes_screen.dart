import 'package:flutter/material.dart';

import '../data/routes_repository.dart';
import '../models/spot.dart';
import '../models/walking_route.dart';
import '../services/map_tile_cache.dart';
import 'route_details_screen.dart';

/// Список заранее подготовленных прогулок по Ижевску.
class RoutesScreen extends StatefulWidget {
  const RoutesScreen({
    super.key,
    required this.spots,
    required this.visitedIds,
    this.tileCache,
  });

  final List<Spot> spots;
  final Set<String> visitedIds;
  final MapTileCache? tileCache;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  final _repository = RoutesRepository();
  late final Map<String, Spot> _spotsById = {
    for (final spot in widget.spots) spot.id: spot,
  };
  late final Future<List<WalkingRoute>> _routesFuture = _repository.load();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Маршруты')),
      body: SafeArea(
        top: false,
        bottom: true,
        child: FutureBuilder<List<WalkingRoute>>(
          future: _routesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final routes = snapshot.data ?? const <WalkingRoute>[];
            if (routes.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Маршруты пока не готовы. Загляни позже.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final sorted = [...routes]
              ..sort((a, b) {
                final scoreA = _score(a);
                final scoreB = _score(b);
                final recommended = scoreB.compareTo(scoreA);
                if (recommended != 0) return recommended;
                return a.title.compareTo(b.title);
              });

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(
                  'Готовые прогулки по Ижевску',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Маршруты работают офлайн. Вверху — те, где осталось '
                  'больше всего неотмеченных мест.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                for (final route in sorted)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _RouteCard(
                      route: route,
                      total: _stopsFor(route).length,
                      visited: _visitedCount(route),
                      recommended: _isRecommended(route),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => RouteDetailsScreen(
                            route: route,
                            spotsById: _spotsById,
                            visitedIds: widget.visitedIds,
                            tileCache: widget.tileCache,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Spot> _stopsFor(WalkingRoute route) {
    return [for (final id in route.spotIds) ?_spotsById[id]];
  }

  int _visitedCount(WalkingRoute route) {
    return _stopsFor(
      route,
    ).where((spot) => widget.visitedIds.contains(spot.id)).length;
  }

  int _score(WalkingRoute route) {
    final stops = _stopsFor(route);
    if (stops.isEmpty) return 0;
    return stops.length - _visitedCount(route);
  }

  bool _isRecommended(WalkingRoute route) {
    final stops = _stopsFor(route);
    if (stops.length < 3) return false;
    final unvisited = stops.length - _visitedCount(route);
    return unvisited >= 3 && unvisited / stops.length >= 0.5;
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.route,
    required this.total,
    required this.visited,
    required this.recommended,
    required this.onTap,
  });

  final WalkingRoute route;
  final int total;
  final int visited;
  final bool recommended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = total == 0 ? 0.0 : visited / total;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      route.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (recommended)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Рекомендуем',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                route.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _Meta(
                    icon: Icons.route_outlined,
                    text: '${route.distanceKm.toStringAsFixed(1)} км',
                  ),
                  _Meta(
                    icon: Icons.schedule_outlined,
                    text: route.durationLabel,
                  ),
                  _Meta(
                    icon: Icons.place_outlined,
                    text: 'Открыто $visited из $total',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: progress, minHeight: 6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
