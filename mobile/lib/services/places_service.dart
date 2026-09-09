import 'package:dio/dio.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/maps_config.dart';

class PlacesPrediction {
  const PlacesPrediction({required this.placeId, required this.description});

  factory PlacesPrediction.fromJson(Map<String, dynamic> json) {
    return PlacesPrediction(
      placeId: json['place_id'] as String? ?? '',
      description: json['description'] as String? ?? '',
    );
  }

  final String placeId;
  final String description;
}

class AddressSelection {
  const AddressSelection({
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  final String address;
  final double latitude;
  final double longitude;

  LatLng get latLng => LatLng(latitude, longitude);

  AddressSelection copyWith({
    String? address,
    double? latitude,
    double? longitude,
  }) {
    return AddressSelection(
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }
}

/// Geocode result types, best first. A street address is what a rider can
/// actually drive to; a `plus_code`-only result is not.
const _geocodeTypePreference = <String>[
  'street_address',
  'premise',
  'route',
  'point_of_interest',
];

/// A Plus Code (open location code), e.g. `H25F+F8R`. The code alphabet
/// deliberately excludes look-alike characters, which is what makes this
/// cheap to detect without matching ordinary street names.
final _plusCodePattern = RegExp(
  r'^[23456789CFGHJMPQRVWX]{4,}\+[23456789CFGHJMPQRVWX]{2,}(?![0-9A-Za-z+])',
  caseSensitive: false,
);

/// `14.40810, 121.04150` - a raw pin, not an address someone can deliver to.
final _coordinatePairPattern = RegExp(
  r'^[-+]?\d{1,3}(\.\d+)?\s*,\s*[-+]?\d{1,3}(\.\d+)?$',
);

/// Locale drift between the two Google paths (QA F34). Autocomplete returns
/// the English exonyms; the geocoder hands back the Tagalog ones for the same
/// place, so a saved address reads `Kalakhang Maynila` where the searched one
/// reads `Metro Manila`. This is deliberately a short, literal table of the
/// names inside the coverage area - not a translator.
const _placeNameAliases = <String, String>{
  'kalakhang maynila': 'Metro Manila',
  'maynila': 'Manila',
  'lungsod ng maynila': 'Manila',
  'lungsod quezon': 'Quezon City',
  'lungsod ng quezon': 'Quezon City',
  'timog katagalugan': 'Calabarzon',
  'gitnang luzon': 'Central Luzon',
  'lalawigan ng cavite': 'Cavite',
  'lalawigan ng bulacan': 'Bulacan',
  'pilipinas': 'Philippines',
};

/// True when [value] starts with a Plus Code, which Google can return as the
/// street component of `formatted_address` even under a `result_type` filter.
bool startsWithPlusCode(String value) {
  return _plusCodePattern.hasMatch(value.trim());
}

/// True when [value] is a bare `lat, lng` pair rather than an address.
bool looksLikeCoordinatePair(String value) {
  return _coordinatePairPattern.hasMatch(value.trim());
}

/// Rewrites the components of [address] through [_placeNameAliases] so the
/// geocode path names a city the same way the search path does.
String normalizePlaceNames(String address) {
  final parts = address
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .map((part) => _placeNameAliases[part.toLowerCase()] ?? part)
      .toList();
  return parts.join(', ');
}

/// Drops a leading Plus Code and keeps what names the place - `H25F+F8R,
/// Valero, Makati, Metro Manila` becomes `Valero, Makati, Metro Manila`.
///
/// Returns null when nothing usable is left (fewer than two components), so
/// the caller can ask for a typed address instead of showing a locality alone.
String? stripLeadingPlusCode(String address) {
  final trimmed = address.trim();
  final match = _plusCodePattern.firstMatch(trimmed);
  if (match == null) {
    return null;
  }

  final rest = trimmed
      .substring(match.end)
      .replaceFirst(RegExp(r'^[\s,]+'), '')
      .trim();
  final parts = rest
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.length < 2) {
    return null;
  }
  return parts.join(', ');
}

/// Picks the best `formatted_address` out of a geocode `results` array.
///
/// Walks the type preference first, skipping any candidate that leads with a
/// Plus Code, then falls back to any named result, and only then to a Plus
/// Code with its code component removed. Null means "nothing nameable here".
String? selectGeocodedAddress(List<dynamic> results) {
  final candidates = results.whereType<Map<String, dynamic>>().toList();

  for (final type in _geocodeTypePreference) {
    for (final candidate in candidates) {
      if (!_hasType(candidate, type)) {
        continue;
      }
      final address = _formattedAddress(candidate);
      if (address == null || startsWithPlusCode(address)) {
        continue;
      }
      return normalizePlaceNames(address);
    }
  }

  for (final candidate in candidates) {
    final address = _formattedAddress(candidate);
    if (address == null || startsWithPlusCode(address)) {
      continue;
    }
    return normalizePlaceNames(address);
  }

  for (final candidate in candidates) {
    final address = _formattedAddress(candidate);
    if (address == null) {
      continue;
    }
    final withoutCode = stripLeadingPlusCode(address);
    if (withoutCode != null) {
      return normalizePlaceNames(withoutCode);
    }
  }

  return null;
}

bool _hasType(Map<String, dynamic> candidate, String type) {
  final types = candidate['types'] as List<dynamic>? ?? const [];
  return types.whereType<String>().contains(type);
}

String? _formattedAddress(Map<String, dynamic> candidate) {
  final address = (candidate['formatted_address'] as String?)?.trim();
  if (address == null || address.isEmpty) {
    return null;
  }
  return address;
}

class GooglePlacesService {
  GooglePlacesService({Dio? dio, String? apiKey})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ),
          ),
      _apiKey = apiKey;

  final Dio _dio;
  final String? _apiKey;

  String? get _key => _apiKey ?? MapsConfig.googleMapsApiKey;

  Future<List<PlacesPrediction>> autocomplete(String input) async {
    final query = input.trim();
    final key = _key;
    if (key == null || query.length < 3) {
      return const [];
    }

    final data = await _get(
      'https://maps.googleapis.com/maps/api/place/autocomplete/json',
      queryParameters: {
        'input': query,
        'key': key,
        'components': 'country:ph',
        'language': 'en',
        'location':
            '${MapsConfig.metroManilaCenter.latitude},${MapsConfig.metroManilaCenter.longitude}',
        'radius': '70000',
      },
    );

    final status = data['status'] as String? ?? '';
    if (status == 'ZERO_RESULTS') {
      return const [];
    }
    if (status != 'OK') {
      throw Exception(_mapsError(data, 'Unable to search addresses.'));
    }

    final predictions = data['predictions'] as List<dynamic>? ?? const [];
    return predictions
        .map((item) => PlacesPrediction.fromJson(item as Map<String, dynamic>))
        .where((item) => item.placeId.isNotEmpty && item.description.isNotEmpty)
        .toList();
  }

  Future<AddressSelection> details(String placeId) async {
    final key = _key;
    if (key == null) {
      throw Exception('Google Maps is not configured.');
    }

    final data = await _get(
      'https://maps.googleapis.com/maps/api/place/details/json',
      queryParameters: {
        'place_id': placeId,
        'key': key,
        'language': 'en',
        'fields': 'formatted_address,geometry,name',
      },
    );

    final status = data['status'] as String? ?? '';
    if (status != 'OK') {
      throw Exception(_mapsError(data, 'Unable to load the selected address.'));
    }

    final result = data['result'] as Map<String, dynamic>? ?? const {};
    final geometry = result['geometry'] as Map<String, dynamic>? ?? const {};
    final location = geometry['location'] as Map<String, dynamic>? ?? const {};
    final latitude = (location['lat'] as num?)?.toDouble();
    final longitude = (location['lng'] as num?)?.toDouble();
    if (latitude == null || longitude == null) {
      throw Exception('The selected address has no map location.');
    }

    final address =
        result['formatted_address'] as String? ??
        result['name'] as String? ??
        '';

    return AddressSelection(
      // Normalised on this path too, so a searched address and a geocoded one
      // never name the same city two ways.
      address: normalizePlaceNames(address),
      latitude: latitude,
      longitude: longitude,
    );
  }

  Future<String?> reverseGeocode(LatLng position) async {
    final key = _key;
    if (key == null) {
      return null;
    }

    final data = await _get(
      'https://maps.googleapis.com/maps/api/geocode/json',
      queryParameters: {
        'latlng': '${position.latitude},${position.longitude}',
        'key': key,
        'language': 'en',
        // Same country bias the autocomplete path applies with
        // `components: country:ph`; without it the geocoder localises to
        // whatever it infers from the request.
        'region': 'ph',
        'result_type': 'street_address|premise|route|point_of_interest',
      },
    );

    final status = data['status'] as String? ?? '';
    if (status == 'ZERO_RESULTS' || status == 'REQUEST_DENIED') {
      return null;
    }
    if (status != 'OK') {
      throw Exception(_mapsError(data, 'Unable to resolve this map point.'));
    }

    final results = data['results'] as List<dynamic>? ?? const [];
    if (results.isEmpty) {
      return null;
    }
    return selectGeocodedAddress(results);
  }

  Future<Map<String, dynamic>> _get(
    String url, {
    required Map<String, dynamic> queryParameters,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        url,
        queryParameters: queryParameters,
      );
      final payload = response.data;
      if (payload is Map<String, dynamic>) {
        return payload;
      }
      throw Exception('Maps returned an unexpected response.');
    } on DioException catch (error) {
      throw Exception(
        error.response?.statusMessage ?? 'Unable to reach Google Maps.',
      );
    }
  }

  String _mapsError(Map<String, dynamic> data, String fallback) {
    final message = data['error_message'] as String?;
    if (message != null && message.trim().isNotEmpty) {
      return message.trim();
    }
    return fallback;
  }
}
