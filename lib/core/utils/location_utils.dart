import 'dart:math';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationResult {
  final double latitude;
  final double longitude;
  final String? suggestedLandmark;

  const LocationResult({
    required this.latitude,
    required this.longitude,
    this.suggestedLandmark,
  });
}

/// Handles Android runtime GPS permissions safely and fetches current position.
class LocationUtils {
  LocationUtils._();

  static Future<LocationResult> getCurrentLocation({bool reverseGeocode = true}) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('GPS is turned off. Please enable Location Services.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied. You can still tap the map to drop a pin.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'Location permission permanently denied. Enable it in Android App Settings or drop a pin manually.',
      );
    }

    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 12),
    );

    String? landmark;
    if (reverseGeocode) {
      try {
        final marks = await placemarkFromCoordinates(pos.latitude, pos.longitude);
        if (marks.isNotEmpty) {
          final m = marks.first;
          final parts = [m.street, m.subLocality, m.locality]
              .where((e) => e != null && e.trim().isNotEmpty)
              .map((e) => e!.trim())
              .toSet()
              .toList();
          if (parts.isNotEmpty) landmark = parts.join(', ');
        }
      } catch (_) {
        // Reverse geocoding is optional (fails offline).
      }
    }

    return LocationResult(
      latitude: pos.latitude,
      longitude: pos.longitude,
      suggestedLandmark: landmark,
    );
  }

  /// Great-circle distance in meters between two GPS coordinates (Haversine).
  static double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final phi1 = lat1 * pi / 180.0;
    final phi2 = lat2 * pi / 180.0;
    final dPhi = (lat2 - lat1) * pi / 180.0;
    final dLambda = (lon2 - lon1) * pi / 180.0;
    final a = pow(sin(dPhi / 2), 2) + cos(phi1) * cos(phi2) * pow(sin(dLambda / 2), 2);
    return 2 * r * atan2(sqrt(a), sqrt(1 - a));
  }

  /// Formats a distance nicely for issue cards (e.g., `350 m away` / `2.4 km away`).
  static String formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m away';
    return '${(meters / 1000).toStringAsFixed(1)} km away';
  }
}
