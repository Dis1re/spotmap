import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotmap/data/app_settings.dart';
import 'package:spotmap/data/nearby_store.dart';
import 'package:spotmap/data/notification_content.dart';
import 'package:spotmap/models/spot.dart';
import 'package:spotmap/models/spot_category.dart';
import 'package:spotmap/models/spot_details.dart';

void main() {
  const spots = [
    Spot(
      id: 'node/1',
      name: 'Памятник пельменю',
      lat: 56.842276,
      lon: 53.239447,
      category: SpotCategory.monument,
    ),
    Spot(
      id: 'node/2',
      name: 'Ротонда',
      lat: 56.845635,
      lon: 53.197571,
      category: SpotCategory.attraction,
    ),
  ];
  const details = {
    'node/1': SpotDetails(
      fact: 'Памятник установили в 2004 году у ресторана «Позимь».',
      history: 'История памятника.',
    ),
    'node/2': SpotDetails(
      fact: 'Ротонда стоит в Летнем саду у Ижевского пруда.',
    ),
  };

  List<DailyMessage> build({
    AppSettings settings = const AppSettings(),
    Set<String> visitedIds = const {},
    NearbyCandidate? nearby,
    int exploredZones = 10,
    int totalZones = 100,
  }) {
    return buildDailyMessages(
      settings: settings,
      spots: spots,
      details: details,
      visitedIds: visitedIds,
      exploredZones: exploredZones,
      totalZones: totalZones,
      nearby: nearby,
      now: DateTime(2026, 12, 23, 12),
      random: Random(1),
    );
  }

  test('планирует 7 уведомлений и ставит "ты проходил рядом" первым', () {
    final messages = build(
      nearby: NearbyCandidate(
        spotId: 'node/1',
        detectedAt: DateTime(2026, 12, 23, 11),
      ),
    );

    expect(messages.length, 7);
    expect(messages.first.title, 'Ты проходил рядом');
    expect(messages.first.spotId, 'node/1');
    expect(messages.first.body, contains('Памятник пельменю'));
    expect(messages.first.scheduledAt, DateTime(2026, 12, 23, 19));
    expect(messages[1].title, 'А ты знал?');
  });

  test('без nearby первым идёт факт дня', () {
    final messages = build();

    expect(messages.length, 7);
    expect(messages.first.title, 'А ты знал?');
    expect(messages.first.spotId, isNotNull);
    expect(messages[2].title, 'Твоя карта');
    expect(messages[2].body, contains('10%'));
  });

  test('уже посещённое место не используется для "ты проходил рядом"', () {
    final messages = build(
      visitedIds: {'node/1'},
      nearby: NearbyCandidate(
        spotId: 'node/1',
        detectedAt: DateTime(2026, 12, 23, 11),
      ),
    );

    expect(messages.first.title, isNot('Ты проходил рядом'));
  });

  test('старый nearby не используется', () {
    final messages = build(
      nearby: NearbyCandidate(
        spotId: 'node/1',
        detectedAt: DateTime(2026, 12, 21, 11),
      ),
    );

    expect(messages.first.title, isNot('Ты проходил рядом'));
  });

  test('выключенные уведомления не планируются', () {
    final messages = build(
      settings: const AppSettings(notificationsEnabled: false),
    );

    expect(messages, isEmpty);
  });

  test('если все категории выключены — сообщений нет', () {
    final messages = build(
      settings: const AppSettings(
        notifyFacts: false,
        notifyProgress: false,
        notifyNearby: false,
        notifyAchievements: false,
        notifyRoutes: false,
      ),
    );

    expect(messages, isEmpty);
  });

  test('время после текущего переносится на завтра', () {
    final messages = buildDailyMessages(
      settings: const AppSettings(notificationHour: 9),
      spots: spots,
      details: details,
      visitedIds: const {},
      exploredZones: 0,
      totalZones: 100,
      now: DateTime(2026, 12, 23, 12),
      random: Random(1),
    );

    expect(messages.first.scheduledAt, DateTime(2026, 12, 24, 9));
  });
}
