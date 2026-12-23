import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotmap/models/spot_details.dart';
import 'package:spotmap/models/walking_route.dart';

void main() {
  test('маршруты прогулок валидны и ссылаются на существующие места', () {
    final spots =
        jsonDecode(File('assets/data/izhevsk_spots.json').readAsStringSync())
            as List<dynamic>;
    final spotIds = {
      for (final item in spots) (item as Map<String, dynamic>)['id'].toString(),
    };

    final raw =
        jsonDecode(File('assets/data/walking_routes.json').readAsStringSync())
            as List<dynamic>;
    final routes = [
      for (final item in raw)
        WalkingRoute.fromJson(Map<String, dynamic>.from(item as Map)),
    ];

    expect(routes.length, 7);
    for (final route in routes) {
      expect(route.id, isNotEmpty);
      expect(route.title, isNotEmpty);
      expect(route.description, isNotEmpty);
      expect(route.spotIds.length, greaterThanOrEqualTo(8));
      expect(route.spotIds.toSet().length, route.spotIds.length);
      expect(route.distanceMeters, greaterThan(0));
      expect(route.durationMinutes, greaterThan(0));
      expect(route.polyline.length, greaterThan(1));
      for (final id in route.spotIds) {
        expect(spotIds, contains(id), reason: '${route.id}: нет места $id');
      }
    }
  });

  test('дополнительные карточки заполнены и относятся к существующим местам', () {
    final spots =
        jsonDecode(File('assets/data/izhevsk_spots.json').readAsStringSync())
            as List<dynamic>;
    final spotIds = {
      for (final item in spots) (item as Map<String, dynamic>)['id'].toString(),
    };
    final details =
        jsonDecode(File('assets/data/spot_details.json').readAsStringSync())
            as Map<String, dynamic>;

    expect(details, isNotEmpty);
    var withText = 0;
    var withImages = 0;
    var totalImages = 0;
    for (final entry in details.entries) {
      expect(
        spotIds,
        contains(entry.key),
        reason: 'spot_details содержит неизвестное место ${entry.key}',
      );
      final item = SpotDetails.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
      expect(
        item.fact != null ||
            item.history != null ||
            item.allImages.isNotEmpty ||
            item.address != null ||
            item.website != null ||
            item.openingHours != null,
        isTrue,
        reason: 'пустая карточка для ${entry.key}',
      );
      if (item.fact != null || item.history != null) withText++;
      if (item.allImages.isNotEmpty) {
        withImages++;
        totalImages += item.allImages.length;
        for (final image in item.allImages) {
          expect(image.url, startsWith('http'));
        }
      }
    }

    expect(withText, greaterThanOrEqualTo(100));
    expect(withImages, greaterThanOrEqualTo(75));
    expect(totalImages, greaterThanOrEqualTo(300));
  });
}
