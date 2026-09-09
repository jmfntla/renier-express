import 'dart:math' as math;

const renierExpressCoverageMessage =
    'The address selected is not covered by Renier Express. Please select an address inside the geographic scope of Renier Express.';

class CoverageArea {
  const CoverageArea({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    this.name = '',
  });

  factory CoverageArea.fromJson(Map<String, dynamic> json) {
    return CoverageArea(
      name: json['name'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      radiusKm: (json['radiusKm'] as num?)?.toDouble() ?? 0,
    );
  }

  final String name;
  final double latitude;
  final double longitude;
  final double radiusKm;
}

/// Offline fallback, used before the first successful settings fetch.
///
/// The authoritative list is served by the backend through `GET /settings` and
/// cached in [coverageAreas]. This list used to be the only definition on the
/// client, duplicated byte-for-byte from the server's copy with nothing keeping
/// the two in sync — so changing the service area meant editing it in two
/// languages and shipping an app release.
const fallbackCoverageAreas = <CoverageArea>[
  CoverageArea(
    name: 'Bulacan hub',
    latitude: 14.7946,
    longitude: 120.8799,
    radiusKm: 34,
  ),
  CoverageArea(
    name: 'Pampanga',
    latitude: 15.0343,
    longitude: 120.6840,
    radiusKm: 38,
  ),
  CoverageArea(
    name: 'North Metro',
    latitude: 14.7213,
    longitude: 120.9830,
    radiusKm: 22,
  ),
  CoverageArea(
    name: 'Central Metro',
    latitude: 14.6006,
    longitude: 121.0726,
    radiusKm: 26,
  ),
  CoverageArea(
    name: 'Makati / BGC',
    latitude: 14.5547,
    longitude: 121.0244,
    radiusKm: 16,
  ),
  CoverageArea(
    name: 'Laguna',
    latitude: 14.3214,
    longitude: 121.0790,
    radiusKm: 38,
  ),
  CoverageArea(
    name: 'Cavite',
    latitude: 14.3869,
    longitude: 120.8816,
    radiusKm: 34,
  ),
];

List<CoverageArea> _activeAreas = fallbackCoverageAreas;

/// The areas currently in force — whatever the backend last served.
List<CoverageArea> get coverageAreas => _activeAreas;

/// Adopts the server's definition. Called after settings load; an empty list
/// is ignored so a bad response cannot make every address unbookable.
void setCoverageAreas(List<CoverageArea> areas) {
  if (areas.isNotEmpty) {
    _activeAreas = List.unmodifiable(areas);
  }
}

/// Display label for one of the zone ids stored in
/// `rider_profiles.coverage_zone`.
///
/// Those are raw identifiers — the hub keys the seed writes (`makati`,
/// `bulacan`) and the area-anchor keys the backend matches riders on
/// (`makati_bgc`, `north_metro`, `central_metro`, `south_metro`). Screens were
/// rendering them verbatim, so a rider's coverage read as `makati, bulacan`.
/// Anything not in the map falls back to title-casing the id, so a zone added
/// server-side still reads as a label rather than as an enum value.
String coverageZoneLabel(String zone) {
  final key = zone.trim().toLowerCase().replaceAll('-', '_');
  const labels = <String, String>{
    'bulacan': 'Bulacan',
    'pampanga': 'Pampanga',
    'north_metro': 'North Metro',
    'central_metro': 'Central Metro',
    'makati': 'Makati',
    'makati_bgc': 'Makati / BGC',
    'south_metro': 'South Metro',
    'laguna': 'Laguna',
    'cavite': 'Cavite',
  };
  final known = labels[key];
  if (known != null) return known;
  if (key.isEmpty) return zone;
  return key
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

bool isWithinRenierExpressCoverage(double latitude, double longitude) {
  return _activeAreas.any((area) {
    final distanceKm = _haversineKm(
      latitude,
      longitude,
      area.latitude,
      area.longitude,
    );
    return distanceKm <= area.radiusKm;
  });
}

double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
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
