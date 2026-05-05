import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'runtime_env.dart';

class MapsConfig {
  const MapsConfig._();

  static const metroManilaCenter = LatLng(14.5995, 120.9842);
  static const bulacanHub = LatLng(14.7946, 120.8799);
  static const makatiHub = LatLng(14.5547, 121.0244);
  static const fallbackPickup = LatLng(14.4081, 121.0415);
  static const fallbackDropoff = LatLng(14.4793, 121.0198);

  static String? get googleMapsApiKey {
    final value = RuntimeEnv.googleMapsApiKey;
    if (value == null || _looksLikePlaceholder(value)) {
      return null;
    }
    return value;
  }

  static bool get isConfigured => googleMapsApiKey != null;

  static LatLng? hubLocation(String? hubId) {
    switch (hubId) {
      case 'bulacan':
        return bulacanHub;
      case 'makati':
        return makatiHub;
      default:
        return null;
    }
  }

  static String hubLabel(String? hubId) {
    switch (hubId) {
      case 'bulacan':
        return 'Bulacan Hub';
      case 'makati':
        return 'Makati Hub';
      default:
        return 'Hub';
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
