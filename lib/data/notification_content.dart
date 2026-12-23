import 'dart:math';

import '../models/achievement.dart';
import '../models/spot.dart';
import '../models/spot_details.dart';
import 'app_settings.dart';
import 'nearby_store.dart';

class DailyMessage {
  const DailyMessage({
    required this.scheduledAt,
    required this.title,
    required this.body,
    this.spotId,
  });

  final DateTime scheduledAt;
  final String title;
  final String body;
  final String? spotId;
}

/// Собирает 7 ежедневных локальных уведомлений.
///
/// Всё считается офлайн: факты о местах, прогресс, достижения и одно
/// «ты проходил рядом» из последнего найденного места.
List<DailyMessage> buildDailyMessages({
  required AppSettings settings,
  required List<Spot> spots,
  required Map<String, SpotDetails> details,
  required Set<String> visitedIds,
  required int exploredZones,
  required int totalZones,
  NearbyCandidate? nearby,
  required DateTime now,
  int days = 7,
  Random? random,
}) {
  if (!settings.notificationsEnabled || days <= 0) return const [];

  final rng = random ?? Random(now.year * 1000 + now.month * 31 + now.day);
  final unvisited = spots
      .where((spot) => !visitedIds.contains(spot.id))
      .toList(growable: false);

  final facts = <({Spot spot, String text})>[];
  for (final spot in spots) {
    final detail = details[spot.id];
    final text = detail?.fact?.trim();
    if (text != null && text.isNotEmpty) {
      facts.add((spot: spot, text: text));
      continue;
    }
    final description = spot.description?.trim();
    if (description != null && description.isNotEmpty) {
      facts.add((spot: spot, text: description));
      continue;
    }
    final history = detail?.history?.trim();
    if (history != null && history.isNotEmpty) {
      facts.add((spot: spot, text: history));
    }
  }

  final missedSpot = _missedSpot(
    settings: settings,
    nearby: nearby,
    spots: spots,
    visitedIds: visitedIds,
    now: now,
  );

  final achievements = buildAchievements(
    spots: spots,
    visitedIds: visitedIds,
    exploredZones: exploredZones,
  );
  final unlockedAchievements = achievements
      .where((item) => item.isUnlocked)
      .length;
  final percent = totalZones <= 0
      ? 0
      : ((exploredZones / totalZones) * 100).round();

  final firstDay = DateTime(
    now.year,
    now.month,
    now.day,
    settings.notificationHour,
    settings.notificationMinute,
  );
  final start = firstDay.isAfter(now)
      ? firstDay
      : firstDay.add(const Duration(days: 1));

  final messages = <DailyMessage>[];
  final usedFacts = <String>{};

  DailyMessage? factMessage(int index) {
    if (!settings.notifyFacts || facts.isEmpty) return null;
    var fact = facts[(rng.nextInt(facts.length))];
    if (facts.length > 1) {
      for (var attempt = 0; attempt < 6; attempt++) {
        if (!usedFacts.contains(fact.spot.id)) break;
        fact = facts[rng.nextInt(facts.length)];
      }
    }
    usedFacts.add(fact.spot.id);
    var text = fact.text;
    if (text.length > 190) text = '${text.substring(0, 187)}…';
    return DailyMessage(
      scheduledAt: start.add(Duration(days: index)),
      title: 'А ты знал?',
      body: '${fact.spot.name}: $text',
      spotId: fact.spot.id,
    );
  }

  DailyMessage? progressMessage(int index) {
    if (!settings.notifyProgress) return null;
    final visited = spots.length - unvisited.length;
    return DailyMessage(
      scheduledAt: start.add(Duration(days: index)),
      title: 'Твоя карта',
      body:
          'Открыто $percent% зон Ижевска и $visited из ${spots.length} мест. '
          'Продолжай исследовать город!',
    );
  }

  DailyMessage? achievementsMessage(int index) {
    if (!settings.notifyAchievements) return null;
    return DailyMessage(
      scheduledAt: start.add(Duration(days: index)),
      title: 'Достижения',
      body:
          'Открыто $unlockedAchievements из ${achievements.length} достижений. '
          'Загляни в список — там видно, какие цели уже близко.',
    );
  }

  DailyMessage? routesMessage(int index) {
    if (!settings.notifyRoutes) return null;
    return DailyMessage(
      scheduledAt: start.add(Duration(days: index)),
      title: 'Маршрут для прогулки',
      body:
          'В разделе «Маршруты» есть готовые прогулки по Ижевску. '
          'Выбери тот, где осталось больше всего неотмеченных мест.',
    );
  }

  for (var day = 0; day < days; day++) {
    DailyMessage? message;

    if (day == 0 && missedSpot != null) {
      message = DailyMessage(
        scheduledAt: start,
        title: 'Ты проходил рядом',
        body:
            '«${missedSpot.name}» совсем рядом с твоим маршрутом, '
            'но ещё не отмечен. Посмотреть?',
        spotId: missedSpot.id,
      );
    }

    if (message == null) {
      final slot = day % 7;
      if (slot == 2) message = progressMessage(day);
      if (slot == 4) message = achievementsMessage(day);
      if (slot == 6) message = routesMessage(day);
    }

    message ??= factMessage(day) ?? progressMessage(day);

    if (message != null) messages.add(message);
  }

  return messages;
}

Spot? _missedSpot({
  required AppSettings settings,
  required NearbyCandidate? nearby,
  required List<Spot> spots,
  required Set<String> visitedIds,
  required DateTime now,
}) {
  if (!settings.notifyNearby || nearby == null || !nearby.isFresh(now: now)) {
    return null;
  }
  if (visitedIds.contains(nearby.spotId)) return null;
  for (final spot in spots) {
    if (spot.id == nearby.spotId) return spot;
  }
  return null;
}
