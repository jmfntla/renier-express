import 'dart:math' as math;

const renierExpressCoverageMessage =
    'The address selected is not covered by Renier Express. Please select an address inside the geographic scope of Renier Express.';

class _CoverageArea {
  const _CoverageArea({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
  });

  final double latitude;
  final double longitude;
  final double radiusKm;
}

const _coverageAreas = <_CoverageArea>[
  _CoverageArea(latitude: 14.7946, longitude: 120.8799, radiusKm: 34),
  _CoverageArea(latitude: 15.0343, longitude: 120.6840, radiusKm: 38),
  _CoverageArea(latitude: 14.7213, longitude: 120.9830, radiusKm: 22),
  _CoverageArea(latitude: 14.6006, longitude: 121.0726, radiusKm: 26),
  _CoverageArea(latitude: 14.5547, longitude: 121.0244, radiusKm: 16),
  _CoverageArea(latitude: 14.3214, longitude: 121.0790, radiusKm: 38),
  _CoverageArea(latitude: 14.3869, longitude: 120.8816, radiusKm: 34),
];

bool isWithinRenierExpressCoverage(double latitude, double longitude) {
  return _coverageAreas.any((area) {
    final distanceKm = _haversineKm(
      latitude,
      longitude,
      area.latitude,
      area.longitude,
    );
    return distanceKm <= area.radiusKm;
  });
}

double _haversineKm(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  double toRadians(double value) => value * math.pi / 180;

  const earthRadiusKm = 6371.0;
  final dLat = toRadians(lat2 - lat1);
  final dLon = toRadians(lon2 - lon1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(toRadians(lat1)) *
          math.cos(toRadians(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);

  return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
