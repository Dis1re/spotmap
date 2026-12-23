import 'package:shared_preferences/shared_preferences.dart';

/// Последнее непосещённое место, рядом с которым прошёл пользователь.
class NearbyStore {
  static const _idKey = 'nearby_candidate_id_v1';
  static const _atKey = 'nearby_candidate_at_v1';

  Future<NearbyCandidate?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_idKey);
    final atMillis = prefs.getInt(_atKey);
    if (id == null || id.isEmpty || atMillis == null) return null;
    return NearbyCandidate(
      spotId: id,
      detectedAt: DateTime.fromMillisecondsSinceEpoch(atMillis),
    );
  }

  Future<void> save(NearbyCandidate candidate) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_idKey, candidate.spotId);
    await prefs.setInt(_atKey, candidate.detectedAt.millisecondsSinceEpoch);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_idKey);
    await prefs.remove(_atKey);
  }
}

class NearbyCandidate {
  const NearbyCandidate({required this.spotId, required this.detectedAt});

  final String spotId;
  final DateTime detectedAt;

  bool isFresh({DateTime? now}) {
    final current = now ?? DateTime.now();
    return current.difference(detectedAt) <= const Duration(hours: 24);
  }
}
