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

/**
 * Place names that belong to each bookable area, in the form placeKey() gives.
 *
 * Riders were entered as free text before areas became a fixed list, so stored
 * rows hold names like "Taguig" or "Caloocan". This lets those rows count
 * toward the area they plainly sit in.
 *
 * Matching is on the whole entry, never a substring: "Metro Manila South"
 * contains "manila", and crediting it to Central Metro would report coverage
 * that does not exist. Southern Metro names (Paranaque, Muntinlupa, Las Pinas)
 * are left out for the same reason, since they span several bookable areas.
 */
const AREA_ALIASES: Record<string, readonly string[]> = {
  'Bulacan hub': [
    'bulacan',
    'malolos',
    'meycauayan',
    'san jose del monte',
    'baliwag',
  ],
  Pampanga: ['pampanga', 'san fernando', 'angeles'],
  'North Metro': [
    'north metro manila',
    'caloocan',
    'valenzuela',
    'malabon',
    'navotas',
    'novaliches',
    'north quezon',
    'fairview',
  ],
  'Central Metro': [
    'central metro manila',
    'east metro manila',
    'manila',
    'quezon',
    'san juan',
    'mandaluyong',
    'pasig',
    'marikina',
    'rizal',
    'cainta',
    'taytay',
    'antipolo',
  ],
  'Makati / BGC': [
    'makati',
    'bgc',
    'makati bgc',
    'makati bgc corridor',
    'bonifacio global',
    'taguig',
    'pasay',
    'pateros',
  ],
  Laguna: ['laguna', 'san pedro', 'binan', 'santa rosa', 'cabuyao', 'calamba'],
  Cavite: [
    'cavite',
    'bacoor',
    'imus',
    'dasmarinas',
    'general trias',
    'kawit',
    'noveleta',
    'rosario',
    'tanza',
    'trece martires',
    'silang',
    'carmona',
  ],
};

/** Lower case, no accents, single spaces, no trailing "City". */
function placeKey(text: string): string {
  return text
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/ city$/, '');
}

/** The bookable area one stored or submitted zone refers to, if any. */
export function matchCoverageArea(
  zone: string,
  areas: CoverageArea[],
): string | undefined {
  const key = placeKey(zone);
  if (key.length === 0) return undefined;
  const area =
    areas.find((candidate) => placeKey(candidate.name) === key) ??
    areas.find((candidate) => AREA_ALIASES[candidate.name]?.includes(key));
  return area?.name;
}

/**
 * Splits a rider's zones into the bookable areas they cover and the entries
 * that match nothing. Unmatched entries are reported rather than guessed at:
 * for a safety check, overstating coverage is the failure that matters.
 */
export function resolveRiderCoverage(
  zones: string[],
  areas: CoverageArea[],
): { areaNames: Set<string>; unrecognized: string[] } {
  const areaNames = new Set<string>();
  const unrecognized: string[] = [];
  for (const zone of zones) {
    const matched = matchCoverageArea(zone, areas);
    if (matched) areaNames.add(matched);
    else if (zone.trim().length > 0) unrecognized.push(zone.trim());
  }
  return { areaNames, unrecognized };
}
