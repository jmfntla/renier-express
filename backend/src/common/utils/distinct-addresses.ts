import { normalizeAddress } from '../validation/input-rules';

/**
 * How close two points have to be before they are the same doorstep rather
 * than two addresses on the same street. 40 m is wider than the GPS error on a
 * pinned address and narrower than a city block, so neighbouring buildings
 * still book cleanly.
 */
export const SAME_LOCATION_RADIUS_METRES = 40;

export const SAME_ADDRESS_MESSAGE =
  'Pickup and delivery addresses must be different. A parcel cannot be delivered to the address it was collected from.';

/** Metres between two WGS84 points. Equirectangular is exact enough at 40 m. */
export function metresBetween(
  latA: number,
  lngA: number,
  latB: number,
  lngB: number,
): number {
  const earthRadiusM = 6_371_000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const meanLat = toRad((latA + latB) / 2);
  const dLat = toRad(latB - latA);
  const dLng = toRad(lngB - lngA) * Math.cos(meanLat);
  return Math.sqrt(dLat * dLat + dLng * dLng) * earthRadiusM;
}

/**
 * Whether a booking's pickup and drop-off are the same place.
 *
 * Two independent tests, because either one alone is fooled:
 *   - identical text with different pins is a member who typed the same
 *     address twice and then nudged one marker;
 *   - different text with the same pin is the same building described two
 *     ways ("Unit 4, Elm Tower" and "Elm Tower, Unit 4").
 *
 * A booking that matches on either is a round trip to one doorstep, which the
 * router turns into a pickup stop and a delivery stop at the same coordinates
 * and a rider reads as an instruction to hand the parcel back.
 */
export function isSameLocation(
  pickupAddress: string,
  pickupLat: number,
  pickupLng: number,
  dropoffAddress: string,
  dropoffLat: number,
  dropoffLng: number,
): boolean {
  if (normalizeAddress(pickupAddress) === normalizeAddress(dropoffAddress)) {
    return true;
  }
  return (
    metresBetween(pickupLat, pickupLng, dropoffLat, dropoffLng) <
    SAME_LOCATION_RADIUS_METRES
  );
}
