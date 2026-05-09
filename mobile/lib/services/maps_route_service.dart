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

  // Only cache successful road-following polylines. Straight-line fallbacks stay
  // uncached so a later request can recover once a working API key is present.
  static final Map<String, List<LatLng>> _cache = <String, List<LatLng>>{};
  static const String _legacyAvoidRestrictions = 'highways|tolls';
  static const String _routesApiFieldMask = 'routes.polyline.encodedPolyline';

  final Dio _dio;
  final String? _apiKey;

  String? get _key => _apiKey ?? MapsConfig.googleMapsApiKey;

  static bool _isStraightLine(List<LatLng> result, List<LatLng> input) {
    if (result.length != input.length) return false;
    for (var i = 0; i < result.length; i++) {
      if ((result[i].latitude - input[i].latitude).abs() > 1e-6 ||
          (result[i].longitude - input[i].longitude).abs() > 1e-6) {
        return false;
      }
    }
    return true;
  }

  static String _cacheKey(List<LatLng> points, {bool osrm = false}) {
    final coords = points
        .map(
          (p) =>
              '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}',
        )
        .join('|');
    return osrm ? 'osrm:$coords' : coords;
  }

  Future<List<LatLng>> routePolyline(List<LatLng> points) async {
    if (points.length < 2) return points;

    final key = _key;

    // Prefer motorcycle-aware routing first, then fall back to legacy Google
    // Directions with highway/toll avoidance if Routes API is unavailable.
    if (key != null) {
      final twoWheelerCk = 'two-wheeler:${_cacheKey(points)}';
      final twoWheelerCached = _cache[twoWheelerCk];
      if (twoWheelerCached != null) return twoWheelerCached;

      final twoWheelerResult = await _fetchTwoWheelerPolylineSegments(
        points,
        apiKey: key,
      );
      if (!_isStraightLine(twoWheelerResult, points)) {
        _cache[twoWheelerCk] = twoWheelerResult;
        return twoWheelerResult;
      }

      final googleCk = 'legacy-avoid:${_cacheKey(points)}';
      final googleCached = _cache[googleCk];
      if (googleCached != null) return googleCached;

      final googleResult = await _fetchLegacyAvoidPolylineSegments(
        points,
        apiKey: key,
      );
      if (!_isStraightLine(googleResult, points)) {
        _cache[googleCk] = googleResult;
        return googleResult;
      }
      // Google API failed (key restricted, quota, or network), so fall through to OSRM.
    }

    // OSRM fallback works without an API key and still follows real roads.
    final osrmCk = _cacheKey(points, osrm: true);
    final osrmCached = _cache[osrmCk];
    if (osrmCached != null) return osrmCached;

    final osrmResult = await _fetchOsrmPolyline(points);
    if (!_isStraightLine(osrmResult, points)) {
      _cache[osrmCk] = osrmResult;
    }
    return osrmResult;
  }

  Future<List<LatLng>> _fetchTwoWheelerPolylineSegments(
    List<LatLng> points, {
    required String apiKey,
  }) async {
    // Route each leg independently so every rendered leg starts and ends at the
    // exact stop coordinate under its marker, even when providers snap to roads.
    const maxPointsPerRequest = 2;
    final fullPath = <LatLng>[];
    var segmentStart = 0;

    while (segmentStart < points.length - 1) {
      final segmentEnd = (segmentStart + maxPointsPerRequest - 1)
          .clamp(segmentStart + 1, points.length - 1)
          .toInt();
      final segmentPoints = points.sublist(segmentStart, segmentEnd + 1);
      final segmentPath = await _fetchTwoWheelerSegment(
        segmentPoints,
        apiKey: apiKey,
      );
      final anchoredSegmentPath = _withExactEndpoints(
        segmentPath,
        segmentPoints,
      );
      if (fullPath.isEmpty) {
        fullPath.addAll(anchoredSegmentPath);
      } else if (anchoredSegmentPath.isNotEmpty) {
        fullPath.addAll(anchoredSegmentPath.skip(1));
      }
      segmentStart = segmentEnd;
    }

    return fullPath.isEmpty ? points : fullPath;
  }

  Future<List<LatLng>> _fetchLegacyAvoidPolylineSegments(
    List<LatLng> points, {
    required String apiKey,
  }) async {
    // Route each leg independently so every rendered leg starts and ends at the
    // exact stop coordinate under its marker, even when providers snap to roads.
    const maxPointsPerRequest = 2;
    final fullPath = <LatLng>[];
    var segmentStart = 0;

    while (segmentStart < points.length - 1) {
      final segmentEnd = (segmentStart + maxPointsPerRequest - 1)
          .clamp(segmentStart + 1, points.length - 1)
          .toInt();
      final segmentPoints = points.sublist(segmentStart, segmentEnd + 1);
      final segmentPath = await _fetchLegacyAvoidSegment(
        segmentPoints,
        apiKey: apiKey,
      );
      final anchoredSegmentPath = _withExactEndpoints(
        segmentPath,
        segmentPoints,
      );
      if (fullPath.isEmpty) {
        fullPath.addAll(anchoredSegmentPath);
      } else if (anchoredSegmentPath.isNotEmpty) {
        fullPath.addAll(anchoredSegmentPath.skip(1));
      }
      segmentStart = segmentEnd;
    }

    return fullPath.isEmpty ? points : fullPath;
  }

  Future<List<LatLng>> _fetchTwoWheelerSegment(
    List<LatLng> points, {
    required String apiKey,
  }) async {
    final origin = points.first;
    final destination = points.last;
    final intermediates = points.length > 2
        ? points
              .sublist(1, points.length - 1)
              .map(
                (point) => <String, dynamic>{
                  'location': <String, dynamic>{
                    'latLng': <String, double>{
                      'latitude': point.latitude,
                      'longitude': point.longitude,
                    },
                  },
                },
              )
              .toList(growable: false)
        : const <Map<String, dynamic>>[];

    try {
      final response = await _dio.post<dynamic>(
        'https://routes.googleapis.com/directions/v2:computeRoutes',
        data: <String, dynamic>{
          'origin': <String, dynamic>{
            'location': <String, dynamic>{
              'latLng': <String, double>{
                'latitude': origin.latitude,
                'longitude': origin.longitude,
              },
            },
          },
          'destination': <String, dynamic>{
            'location': <String, dynamic>{
              'latLng': <String, double>{
                'latitude': destination.latitude,
                'longitude': destination.longitude,
              },
            },
          },
          if (intermediates.isNotEmpty) 'intermediates': intermediates,
          'travelMode': 'TWO_WHEELER',
          'routeModifiers': <String, bool>{
            'avoidHighways': true,
            'avoidTolls': true,
          },
          'polylineQuality': 'HIGH_QUALITY',
        },
        options: Options(
          headers: <String, String>{
            'X-Goog-Api-Key': apiKey,
            'X-Goog-FieldMask': _routesApiFieldMask,
          },
        ),
      );

      final payload = response.data;
      if (payload is! Map<String, dynamic>) {
        return points;
      }

      final routes = payload['routes'] as List<dynamic>? ?? const [];
      if (routes.isEmpty) {
        return points;
      }

      final route = routes.first as Map<String, dynamic>;
      final polyline = route['polyline'] as Map<String, dynamic>? ?? const {};
      final encoded = polyline['encodedPolyline'] as String? ?? '';
      if (encoded.isEmpty) {
        return points;
      }

      final decoded = _decodePolyline(encoded);
      return decoded.isEmpty ? points : decoded;
    } on DioException {
      return points;
    }
  }

  Future<List<LatLng>> _fetchLegacyAvoidSegment(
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
          'avoid': _legacyAvoidRestrictions,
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

  Future<List<LatLng>> _fetchOsrmPolyline(List<LatLng> points) async {
    const maxPointsPerRequest = 2;
    final fullPath = <LatLng>[];
    var segmentStart = 0;

    while (segmentStart < points.length - 1) {
      final segmentEnd = (segmentStart + maxPointsPerRequest - 1)
          .clamp(segmentStart + 1, points.length - 1)
          .toInt();
      final segmentPoints = points.sublist(segmentStart, segmentEnd + 1);
      final segmentPath = await _fetchOsrmSegment(segmentPoints);
      final anchoredSegmentPath = _withExactEndpoints(
        segmentPath,
        segmentPoints,
      );
      if (fullPath.isEmpty) {
        fullPath.addAll(anchoredSegmentPath);
      } else if (anchoredSegmentPath.isNotEmpty) {
        fullPath.addAll(anchoredSegmentPath.skip(1));
      }
      segmentStart = segmentEnd;
    }

    return fullPath.isEmpty ? points : fullPath;
  }

  Future<List<LatLng>> _fetchOsrmSegment(List<LatLng> points) async {
    final coordinates = points
        .map((p) => '${p.longitude},${p.latitude}')
        .join(';');
    try {
      final response = await _dio.get<dynamic>(
        'https://router.project-osrm.org/route/v1/driving/$coordinates',
        queryParameters: {'overview': 'full', 'geometries': 'polyline'},
      );

      final payload = response.data;
      if (payload is! Map<String, dynamic>) {
        return points;
      }

      final code = payload['code'] as String? ?? '';
      if (code != 'Ok') {
        return points;
      }

      final routes = payload['routes'] as List<dynamic>? ?? const [];
      if (routes.isEmpty) {
        return points;
      }

      final route = routes.first as Map<String, dynamic>;
      final geometry = route['geometry'] as String? ?? '';
      if (geometry.isEmpty) {
        return points;
      }

      final decoded = _decodePolyline(geometry);
      return decoded.isEmpty ? points : decoded;
    } on DioException {
      return points;
    }
  }

  List<LatLng> _withExactEndpoints(List<LatLng> path, List<LatLng> points) {
    if (points.length < 2) return path;
    if (path.isEmpty) return points;

    final anchored = [...path];
    anchored[0] = points.first;
    anchored[anchored.length - 1] = points.last;
    return anchored;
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
