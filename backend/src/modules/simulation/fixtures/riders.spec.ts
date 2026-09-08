import {
  inferRiderAreas,
  riderHubScore,
} from '../../batch/rider-area-matching';
import { SEED_RIDERS } from './riders';

describe('seed rider roster', () => {
  it('buckets each rider exactly where the roster claims', () => {
    for (const rider of SEED_RIDERS) {
      const areas = [...inferRiderAreas({ coverageZone: rider.coverageZone })];
      expect(areas).toEqual([rider.expectedBucket]);
    }
  });

  it('covers all five rider buckets across six riders', () => {
    const buckets = new Set(SEED_RIDERS.map((rider) => rider.expectedBucket));
    expect(buckets.size).toBe(5);
    expect(SEED_RIDERS).toHaveLength(6);
  });

  it('gives both hubs a strong candidate', () => {
    // A hub with no rider scoring 3 would have every batch assigned on a
    // fallback, which is not what "equally handles all zones" means.
    const bulacan = SEED_RIDERS.map((r) => riderHubScore(r, 'bulacan'));
    const makati = SEED_RIDERS.map((r) => riderHubScore(r, 'makati'));
    expect(Math.max(...bulacan)).toBe(3);
    expect(Math.max(...makati)).toBe(3);
  });

  it('assigns every rider a distinct identity', () => {
    const numbers = SEED_RIDERS.map((r) => r.contactNumber);
    expect(new Set(numbers).size).toBe(numbers.length);
  });
});
