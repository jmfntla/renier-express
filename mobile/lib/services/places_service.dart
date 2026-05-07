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

    return AddressSelection(
      address:
          result['formatted_address'] as String? ??
          result['name'] as String? ??
          '',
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
    return (results.first as Map<String, dynamic>)['formatted_address']
        as String?;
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
