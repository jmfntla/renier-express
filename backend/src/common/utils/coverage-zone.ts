import { haversineKm } from './haversine';

export const RENIER_EXPRESS_COVERAGE_MESSAGE =
  'The address selected is not covered by Renier Express. Please select an address inside the geographic scope of Renier Express.';

export type CoverageArea = {
  /** Human name for the area, so the numbers below are readable. */
  name: string;
  latitude: number;
  longitude: number;
  radiusKm: number;
};

/**
 * Fallback service area, used when `system_config.coverage_areas` is unset.
 *
 * The live definition is served from `GET /settings` so the app validates
 * against whatever the business currently delivers. This list was previously
 * duplicated byte-for-byte in the Flutter client with nothing keeping the two
 * in sync — edit one and the client and server disagree about which addresses
 * are bookable.
 */
export const DEFAULT_COVERAGE_AREAS: CoverageArea[] = [
  { name: 'Bulacan hub', latitude: 14.7946, longitude: 120.8799, radiusKm: 34 },
  { name: 'Pampanga', latitude: 15.0343, longitude: 120.684, radiusKm: 38 },
  { name: 'North Metro', latitude: 14.7213, longitude: 120.983, radiusKm: 22 },
  {
    name: 'Central Metro',
    latitude: 14.6006,
    longitude: 121.0726,
    radiusKm: 26,
  },
  {
    name: 'Makati / BGC',
    latitude: 14.5547,
    longitude: 121.0244,
    radiusKm: 16,
  },
  { name: 'Laguna', latitude: 14.3214, longitude: 121.079, radiusKm: 38 },
  { name: 'Cavite', latitude: 14.3869, longitude: 120.8816, radiusKm: 34 },
];

export function isWithinCoverage(
  latitude: number,
  longitude: number,
  areas: CoverageArea[],
): boolean {
  return areas.some(
    (area) =>
      haversineKm(latitude, longitude, area.latitude, area.longitude) <=
      area.radiusKm,
  );
}

/** Convenience wrapper over the built-in default areas. */
export function isWithinRenierExpressCoverage(
  latitude: number,
  longitude: number,
): boolean {
  return isWithinCoverage(latitude, longitude, DEFAULT_COVERAGE_AREAS);
}
