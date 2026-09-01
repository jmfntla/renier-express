import { HubId, RiderProfile } from '../../store/types';

/**
 * Coarse service areas a rider's free-text coverage zones map onto.
 *
 * Extracted from BatchService, which had grown to ~1,900 lines mixing
 * clustering heuristics, rider scoring, hub arithmetic and CRUD in one class.
 * These functions are pure — coverage strings in, buckets and scores out — so
 * they are testable on their own without standing up repositories.
 */
export type RiderAreaBucket =
  | 'bulacan'
  | 'north_metro'
  | 'central_metro'
  | 'makati_bgc'
  | 'south_metro';

/**
 * Keywords that place a rider in each bucket. A table rather than a chain of
 * `if` statements, so adding a town is a one-line change and every bucket is
 * matched the same way.
 */
const AREA_KEYWORDS: Record<RiderAreaBucket, readonly string[]> = {
  bulacan: ['bulacan', 'pampanga', 'nueva ecija'],
  north_metro: [
    'north metro',
    'north',
    'caloocan',
    'valenzuela',
    'malabon',
    'navotas',
  ],
  central_metro: [
    'central',
    'rizal',
    'manila',
    'quezon',
    'pasig',
    'mandaluyong',
    'san juan',
    'marikina',
    'cainta',
    'taytay',
    'antipolo',
  ],
  makati_bgc: ['makati', 'bgc', 'taguig', 'bonifacio'],
  south_metro: [
    'south metro',
    'south',
    'laguna',
    'pasay',
    'paranaque',
    'muntinlupa',
    'las pinas',
    'pateros',
    'san pedro',
    'binan',
    'santa rosa',
    'cabuyao',
    'calamba',
    'cavite',
    'imus',
    'bacoor',
    'dasmar',
  ],
};

/** How well each bucket serves a hub. Higher is a better match. */
const HUB_AFFINITY: Record<HubId, Partial<Record<RiderAreaBucket, number>>> = {
  makati: { makati_bgc: 3, south_metro: 3, central_metro: 2, north_metro: 1 },
  bulacan: { bulacan: 3, north_metro: 2, central_metro: 1 },
};

/**
 * Which service areas a rider covers, inferred from their free-text zones.
 *
 * A rider with no recognisable zone is treated as central metro rather than
 * unassignable — an unmatched rider would silently drop out of every batch.
 */
export function inferRiderAreas(
  rider: Pick<RiderProfile, 'coverageZone'>,
): Set<RiderAreaBucket> {
  const areas = new Set<RiderAreaBucket>();

  for (const rawZone of rider.coverageZone) {
    const zone = rawZone.toLowerCase();
    for (const [bucket, keywords] of Object.entries(AREA_KEYWORDS)) {
      if (keywords.some((keyword) => zone.includes(keyword))) {
        areas.add(bucket as RiderAreaBucket);
      }
    }
  }

  if (areas.size === 0) {
    areas.add('central_metro');
  }

  return areas;
}

/** 0–3: how suited a rider is to a hub, from their inferred areas. */
export function riderHubScore(
  rider: Pick<RiderProfile, 'coverageZone'>,
  hub: HubId,
): number {
  const areas = inferRiderAreas(rider);
  const affinity = HUB_AFFINITY[hub];
  let best = 0;
  for (const area of areas) {
    best = Math.max(best, affinity[area] ?? 0);
  }
  return best;
}
