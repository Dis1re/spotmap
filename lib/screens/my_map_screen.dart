import 'package:flutter/material.dart';

import '../models/achievement.dart';
import '../models/spot.dart';
import '../models/spot_category.dart';
import '../utils/formatters.dart';

/// Статистика прогресса: зоны, места, категории, достижения и шаги.
class MyMapScreen extends StatelessWidget {
  const MyMapScreen({
    super.key,
    required this.spots,
    required this.visitedIds,
    required this.exploredZones,
    required this.totalZones,
    required this.stepsToday,
  });

  final List<Spot> spots;
  final Set<String> visitedIds;
  final int exploredZones;
  final int totalZones;
  final int stepsToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visited = spots
        .where((spot) => visitedIds.contains(spot.id))
        .toList(growable: false);
    final zoneFraction = totalZones <= 0 ? 0.0 : exploredZones / totalZones;
    final zonePercent = (zoneFraction * 100).round();
    final achievements = buildAchievements(
      spots: spots,
      visitedIds: visitedIds,
      exploredZones: exploredZones,
    );
    final unlocked = achievements.where((item) => item.isUnlocked).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Моя карта')),
      body: SafeArea(
        top: false,
        bottom: true,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Card(
              elevation: 0,
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Открыто зон',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$zonePercent%',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '$exploredZones из $totalZones',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: zoneFraction,
                        minHeight: 8,
                        backgroundColor: theme.colorScheme.onPrimaryContainer
                            .withAlpha(30),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Квадраты 500 × 500 м, открытые по GPS. На отдалении '
                      'они объединяются до 5 км.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.place_outlined,
                    label: 'Мест посещено',
                    value: '${visited.length} / ${spots.length}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatCard(
                    icon: Icons.emoji_events_outlined,
                    label: 'Достижений',
                    value: '$unlocked / ${achievements.length}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatCard(
                    icon: Icons.directions_walk,
                    label: 'Шагов сегодня',
                    value: formatNumber(stepsToday),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'По категориям',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final category in SpotCategory.values)
              if (spots.any((spot) => spot.category == category))
                _CategoryProgress(
                  category: category,
                  visited: spots
                      .where(
                        (spot) =>
                            spot.category == category &&
                            visitedIds.contains(spot.id),
                      )
                      .length,
                  total: spots
                      .where((spot) => spot.category == category)
                      .length,
                ),
            const SizedBox(height: 20),
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.directions_walk,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        stepsLabel(stepsToday),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 6),
            Text(
              value,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryProgress extends StatelessWidget {
  const _CategoryProgress({
    required this.category,
    required this.visited,
    required this.total,
  });

  final SpotCategory category;
  final int visited;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = total == 0 ? 0.0 : visited / total;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: category.color.withAlpha(30),
              shape: BoxShape.circle,
            ),
            child: Icon(category.icon, color: category.color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        category.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '$visited / $total',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 5,
                    color: category.color,
                    backgroundColor: category.color.withAlpha(24),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
