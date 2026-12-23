import 'package:latlong2/latlong.dart';

/// Заранее подготовленный пешеходный маршрут.
class WalkingRoute {
  const WalkingRoute({
    required this.id,
    required this.title,
    required this.description,
    required this.spotIds,
    required this.distanceMeters,
    required this.durationMinutes,
    required this.polyline,
  });

  final String id;
  final String title;
  final String description;
  final List<String> spotIds;
  final int distanceMeters;
  final int durationMinutes;
  final List<LatLng> polyline;

  double get distanceKm => distanceMeters / 1000;

  String get durationLabel {
    if (durationMinutes < 60) return '$durationMinutes мин';
    final hours = durationMinutes ~/ 60;
    final minutes = durationMinutes % 60;
    return minutes == 0 ? '$hours ч' : '$hours ч $minutes мин';
  }

  factory WalkingRoute.fromJson(Map<String, dynamic> json) {
    final polyline = <LatLng>[];
    final rawPolyline = json['polyline'];
    if (rawPolyline is List) {
      for (final point in rawPolyline) {
        if (point is List && point.length >= 2) {
          final lat = _toDouble(point[0]);
          final lon = _toDouble(point[1]);
          if (lat != null && lon != null) polyline.add(LatLng(lat, lon));
        } else if (point is Map) {
          final lat = _toDouble(point['lat']);
          final lon = _toDouble(point['lon']);
          if (lat != null && lon != null) polyline.add(LatLng(lat, lon));
        }
      }
    }

    final spotIds = <String>[];
    final rawSpotIds = json['spotIds'];
    if (rawSpotIds is List) {
      for (final item in rawSpotIds) {
        spotIds.add(item.toString());
      }
    }

    return WalkingRoute(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      spotIds: spotIds,
      distanceMeters: _toDouble(json['distanceMeters'])?.round() ?? 0,
      durationMinutes: _toDouble(json['durationMinutes'])?.round() ?? 0,
      polyline: polyline,
    );
  }

  static double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }
}
