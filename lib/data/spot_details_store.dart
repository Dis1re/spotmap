import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/spot_details.dart';

/// Загружает дополнительный контент о местах из ассета.
class SpotDetailsStore {
  static const _asset = 'assets/data/spot_details.json';

  Map<String, SpotDetails>? _cache;

  Future<Map<String, SpotDetails>> load() async {
    if (_cache != null) return _cache!;

    try {
      final raw = await rootBundle.loadString(_asset);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        _cache = <String, SpotDetails>{};
        return _cache!;
      }

      final result = <String, SpotDetails>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        result[entry.key.toString()] = SpotDetails.fromJson(
          Map<String, dynamic>.from(value),
        );
      }
      _cache = result;
      return result;
    } catch (_) {
      _cache = <String, SpotDetails>{};
      return _cache!;
    }
  }
}
