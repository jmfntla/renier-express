import {
  DEFAULT_COVERAGE_AREAS,
  isWithinCoverage,
} from '../../../common/utils/coverage-zone';
import { inferRiderAreas } from '../../batch/rider-area-matching';
import { OUT_OF_COVERAGE_PLACE, SEED_PLACES } from './geo';

describe('seed geography fixtures', () => {
  it('places every fixture inside the live coverage definition', () => {
    const outside = SEED_PLACES.filter(
      (place) =>
        !isWithinCoverage(
          place.latitude,
          place.longitude,
          DEFAULT_COVERAGE_AREAS,
        ),
    ).map((place) => place.label);

    // A fixture drifting outside coverage would make the seeder fail halfway
    // through with a validation error, so it is caught here instead.
    expect(outside).toEqual([]);
  });

  it('keeps the out-of-coverage fixture genuinely out of coverage', () => {
    expect(
      isWithinCoverage(
        OUT_OF_COVERAGE_PLACE.latitude,
        OUT_OF_COVERAGE_PLACE.longitude,
        DEFAULT_COVERAGE_AREAS,
      ),
    ).toBe(false);
  });

  it('labels each fixture with the rider bucket that actually serves it', () => {
    // Keyword matching runs against a *rider's* zone list, and riders are
    // given area names rather than individual town names, so that is what is
    // asserted here.
    for (const place of SEED_PLACES) {
      const areas = inferRiderAreas({ coverageZone: [place.area] });
      expect([...areas]).toContain(place.bucket);
    }
  });

  it('covers all five rider buckets', () => {
    expect(new Set(SEED_PLACES.map((p) => p.bucket)).size).toBe(5);
  });
});
