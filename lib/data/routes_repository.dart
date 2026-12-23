import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/walking_route.dart';

class RoutesRepository {
  static const _asset = 'assets/data/walking_routes.json';

  List<WalkingRoute>? _cache;

  Future<List<WalkingRoute>> load() async {
    if (_cache != null) return _cache!;

    try {
      final raw = await rootBundle.loadString(_asset);
      final decoded = jsonDecode(raw);
      if (decoded is! List) return _cache = const [];

      final result = <WalkingRoute>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final route = WalkingRoute.fromJson(Map<String, dynamic>.from(item));
        if (route.id.isNotEmpty && route.title.isNotEmpty) result.add(route);
      }
      return _cache = result;
    } catch (_) {
      return _cache = const [];
    }
  }
}
