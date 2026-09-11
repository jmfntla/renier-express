import {
  isSameLocation,
  metresBetween,
  SAME_LOCATION_RADIUS_METRES,
} from './distinct-addresses';

describe('metresBetween', () => {
  it('measures a short hop to within a few metres', () => {
    // 0.001 degrees of latitude is ~111 m anywhere on earth.
    expect(metresBetween(14.55, 121.02, 14.551, 121.02)).toBeGreaterThan(105);
    expect(metresBetween(14.55, 121.02, 14.551, 121.02)).toBeLessThan(118);
  });

  it('is zero for the same point', () => {
    expect(metresBetween(14.55, 121.02, 14.55, 121.02)).toBe(0);
  });
});

describe('isSameLocation', () => {
  const call = (
    pickupAddress: string,
    pickupLat: number,
    pickupLng: number,
    dropoffAddress: string,
    dropoffLat: number,
    dropoffLng: number,
  ) =>
    isSameLocation(
      pickupAddress,
      pickupLat,
      pickupLng,
      dropoffAddress,
      dropoffLat,
      dropoffLng,
    );

  it('catches one address typed twice, whatever its spacing and punctuation', () => {
    expect(
      call(
        '12 Rizal St., Bacoor, Cavite',
        14.45,
        120.95,
        '12  rizal st   Bacoor  Cavite',
        // Pins deliberately far apart, so only the text comparison can catch it.
        14.48,
        120.99,
      ),
    ).toBe(true);
  });

  it('catches one building described two ways, by its pin', () => {
    expect(
      call(
        'Unit 4, Elm Tower',
        14.5547,
        121.0244,
        'Elm Tower, Unit 4',
        14.55472,
        121.02442,
      ),
    ).toBe(true);
  });

  it('lets neighbouring buildings through', () => {
    // ~110 m apart, comfortably outside the radius.
    expect(
      call('12 Rizal St', 14.45, 120.95, '14 Rizal St', 14.451, 120.95),
    ).toBe(false);
  });

  it('treats a point just inside the radius as the same doorstep', () => {
    // Half the radius north of the pickup.
    const halfRadiusDegrees = SAME_LOCATION_RADIUS_METRES / 2 / 111_320;
    expect(
      call(
        'Warehouse gate A',
        14.45,
        120.95,
        'Warehouse gate B',
        14.45 + halfRadiusDegrees,
        120.95,
      ),
    ).toBe(true);
  });
});
