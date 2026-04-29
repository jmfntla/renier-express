import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MapsConfig {
  const MapsConfig._();

  static const metroManilaCenter = LatLng(14.5995, 120.9842);
  static const fallbackPickup = LatLng(14.4081, 121.0415);
  static const fallbackDropoff = LatLng(14.4793, 121.0198);

  static String? get googleMapsApiKey {
    final value = _envValue('GOOGLE_MAPS_API_KEY');
    if (value == null || _looksLikePlaceholder(value)) {
      return null;
    }
    return value;
  }

  static bool get isConfigured => googleMapsApiKey != null;

  static String? _envValue(String key) {
    try {
      final value = dotenv.env[key]?.trim();
      return value == null || value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  static bool _looksLikePlaceholder(String value) {
    final normalized = value.toLowerCase();
    return normalized == 'maps-key' ||
        normalized == 'google-maps-api-key' ||
        normalized.contains('placeholder') ||
        normalized.contains('example') ||
        normalized.contains('your-') ||
        normalized.contains('todo');
  }
}
