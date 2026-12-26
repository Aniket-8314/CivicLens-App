import 'package:dio/dio.dart';

import '../config/app_config.dart';

/// A place result returned by OpenStreetMap Nominatim search.
class PlaceSuggestion {
  final String displayName;
  final String shortName;
  final double latitude;
  final double longitude;

  const PlaceSuggestion({
    required this.displayName,
    required this.shortName,
    required this.latitude,
    required this.longitude,
  });

  factory PlaceSuggestion.fromNominatimJson(Map<String, dynamic> json) {
    final full = (json['display_name'] as String?)?.trim() ?? 'Selected place';
    final name = (json['name'] as String?)?.trim();
    final short = (name != null && name.isNotEmpty)
        ? name
        : full.split(',').first.trim();

    return PlaceSuggestion(
      displayName: full,
      shortName: short.isNotEmpty ? short : full,
      latitude: double.tryParse('${json['lat']}') ?? AppConfig.defaultLat,
      longitude: double.tryParse('${json['lon']}') ?? AppConfig.defaultLng,
    );
  }
}

/// Free place/landmark search using OpenStreetMap Nominatim (no API key needed).
class PlaceSearchService {
  PlaceSearchService._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://nominatim.openstreetmap.org',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        // Nominatim requires a descriptive User-Agent identifying the app.
        'User-Agent': 'CivicLens-Android/${AppConfig.appVersion}',
        'Accept': 'application/json',
      },
    ),
  );

  static Future<List<PlaceSuggestion>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 3) return const [];

    try {
      final res = await _dio.get('/search', queryParameters: {
        'q': trimmed,
        'format': 'jsonv2',
        'limit': 5,
        'addressdetails': 0,
      });
      final list = res.data;
      if (list is! List) return const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(PlaceSuggestion.fromNominatimJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
