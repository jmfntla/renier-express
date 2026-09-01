/**
 * Default geography for rider-to-cluster matching.
 *
 * These were `private static readonly` maps inside BatchService, which made
 * opening a service area or correcting an adjacency a source edit and a
 * redeploy for what is an operations decision. They now seed
 * `system_config.area_anchors` / `adjacent_areas` and are only the fallback.
 */
export const DEFAULT_AREA_ANCHORS: Record<
  string,
  { latitude: number; longitude: number }
> = {
  bulacan: { latitude: 14.812, longitude: 120.967 },
  north_metro: { latitude: 14.695, longitude: 120.99 },
  central_metro: { latitude: 14.604, longitude: 121.032 },
  makati_bgc: { latitude: 14.554, longitude: 121.045 },
  south_metro: { latitude: 14.49, longitude: 121.02 },
};

export const DEFAULT_ADJACENT_AREAS: Record<string, string[]> = {
  bulacan: ['north_metro'],
  north_metro: ['bulacan', 'central_metro'],
  central_metro: ['north_metro', 'makati_bgc', 'south_metro'],
  makati_bgc: ['central_metro', 'south_metro'],
  south_metro: ['makati_bgc', 'central_metro'],
};
