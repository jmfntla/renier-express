import { haversineKm } from './haversine';

export const RENIER_EXPRESS_COVERAGE_MESSAGE =
  'The address selected is not covered by Renier Express. Please select an address inside the geographic scope of Renier Express.';

type CoverageArea = {
  latitude: number;
  longitude: number;
  radiusKm: number;
};

const COVERAGE_AREAS: CoverageArea[] = [
  { latitude: 14.7946, longitude: 120.8799, radiusKm: 34 },
  { latitude: 15.0343, longitude: 120.684, radiusKm: 38 },
  { latitude: 14.7213, longitude: 120.983, radiusKm: 22 },
  { latitude: 14.6006, longitude: 121.0726, radiusKm: 26 },
  { latitude: 14.5547, longitude: 121.0244, radiusKm: 16 },
  { latitude: 14.3214, longitude: 121.079, radiusKm: 38 },
  { latitude: 14.3869, longitude: 120.8816, radiusKm: 34 },
];

export function isWithinRenierExpressCoverage(
  latitude: number,
  longitude: number,
): boolean {
  return COVERAGE_AREAS.some((area) => {
    const distanceKm = haversineKm(
      latitude,
      longitude,
      area.latitude,
      area.longitude,
    );
    return distanceKm <= area.radiusKm;
  });
}
