import { inferRiderAreas, riderHubScore } from './rider-area-matching';

const rider = (...coverageZone: string[]) => ({ coverageZone });

describe('rider area matching', () => {
  describe('inferRiderAreas', () => {
    it('maps town names onto their service area', () => {
      expect([...inferRiderAreas(rider('Bacoor, Cavite'))]).toEqual([
        'south_metro',
      ]);
      expect([...inferRiderAreas(rider('Taguig BGC'))]).toEqual(['makati_bgc']);
      expect([...inferRiderAreas(rider('Malolos, Bulacan'))]).toEqual([
        'bulacan',
      ]);
    });

    it('is case insensitive and handles several zones at once', () => {
      const areas = inferRiderAreas(rider('MAKATI', 'quezon city'));
      expect(areas.has('makati_bgc')).toBe(true);
      expect(areas.has('central_metro')).toBe(true);
    });

    it('falls back to central metro rather than leaving a rider unassignable', () => {
      expect([...inferRiderAreas(rider('somewhere unrecognised'))]).toEqual([
        'central_metro',
      ]);
      expect([...inferRiderAreas(rider())]).toEqual(['central_metro']);
    });
  });

  describe('riderHubScore', () => {
    it('scores a rider highest for the hub their area serves', () => {
      expect(riderHubScore(rider('Makati'), 'makati')).toBe(3);
      expect(riderHubScore(rider('Bulacan'), 'bulacan')).toBe(3);
    });

    it('gives a partial score for a neighbouring area', () => {
      expect(riderHubScore(rider('Quezon City'), 'makati')).toBe(2);
      expect(riderHubScore(rider('Caloocan'), 'bulacan')).toBe(2);
    });

    it('takes the best of several areas rather than the first', () => {
      expect(riderHubScore(rider('Caloocan', 'Makati'), 'makati')).toBe(3);
    });

    it('scores zero where there is no affinity at all', () => {
      expect(riderHubScore(rider('Bulacan'), 'makati')).toBe(0);
    });
  });
});
