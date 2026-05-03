import 'package:dio/dio.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/maps_config.dart';

class GoogleMapsRouteService {
  GoogleMapsRouteService({Dio? dio, String? apiKey})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
            ),
          ),
      _apiKey = apiKey;

  static final Map<String, Future<List<LatLng>>> _cache =
      <String, Future<List<LatLng>>>{};

  final Dio _dio;
  final String? _apiKey;

  String? get _key => _apiKey ?? MapsConfig.googleMapsApiKey;

  Future<List<LatLng>> routePolyline(List<LatLng> points) {
    final key = _key;
    if (key == null || points.length < 2) {
      return Future.value(points);
    }

    final cacheKey = points
        .map(
          (point) =>
              '${point.latitude.toStringAsFixed(5)},${point.longitude.toStringAsFixed(5)}',
        )
        .join('|');

    return _cache.putIfAbsent(
      cacheKey,
      () => _fetchPolylineSegments(points, apiKey: key),
    );
  }

  Future<List<LatLng>> _fetchPolylineSegments(
    List<LatLng> points, {
    required String apiKey,
  }) async {
    const maxPointsPerRequest = 25;
    final fullPath = <LatLng>[];
    var segmentStart = 0;

    while (segmentStart < points.length - 1) {
      final segmentEnd = (segmentStart + maxPointsPerRequest - 1)
          .clamp(segmentStart + 1, points.length - 1)
          .toInt();
      final segmentPoints = points.sublist(segmentStart, segmentEnd + 1);
      final segmentPath = await _fetchSegment(segmentPoints, apiKey: apiKey);
      if (fullPath.isEmpty) {
        fullPath.addAll(segmentPath);
      } else if (segmentPath.isNotEmpty) {
        fullPath.addAll(segmentPath.skip(1));
      }
      segmentStart = segmentEnd;
    }

    return fullPath.isEmpty ? points : fullPath;
  }

  Future<List<LatLng>> _fetchSegment(
    List<LatLng> points, {
    required String apiKey,
  }) async {
    final origin = points.first;
    final destination = points.last;
    final waypoints = points.length > 2
        ? points
              .sublist(1, points.length - 1)
              .map((point) => '${point.latitude},${point.longitude}')
              .join('|')
        : null;

    try {
      final response = await _dio.get<dynamic>(
        'https://maps.googleapis.com/maps/api/directions/json',
        queryParameters: {
          'origin': '${origin.latitude},${origin.longitude}',
          'destination': '${destination.latitude},${destination.longitude}',
          'mode': 'driving',
          'alternatives': 'false',
          'key': apiKey,
          if (waypoints != null && waypoints.isNotEmpty) 'waypoints': waypoints,
        },
      );

      final payload = response.data;
      if (payload is! Map<String, dynamic>) {
        return points;
      }

      final status = payload['status'] as String? ?? '';
      if (status != 'OK') {
        return points;
      }

      final routes = payload['routes'] as List<dynamic>? ?? const [];
      if (routes.isEmpty) {
        return points;
      }

      final route = routes.first as Map<String, dynamic>;
      final overview =
          route['overview_polyline'] as Map<String, dynamic>? ?? const {};
      final encoded = overview['points'] as String? ?? '';
      if (encoded.isEmpty) {
        return points;
      }

      final decoded = _decodePolyline(encoded);
      return decoded.isEmpty ? points : decoded;
    } on DioException {
      return points;
    }
  }

  List<LatLng> _decodePolyline(String encoded) {
    final coordinates = <LatLng>[];
    var index = 0;
    var latitude = 0;
    var longitude = 0;

    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int byte;

      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);
      final deltaLatitude = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      latitude += deltaLatitude;

      shift = 0;
      result = 0;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);
      final deltaLongitude = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      longitude += deltaLongitude;

      coordinates.add(LatLng(latitude / 1e5, longitude / 1e5));
    }

    return coordinates;
  }
}
