import { assignNearestHub } from './hub-assignment';

describe('assignNearestHub', () => {
  const hubs = {
    bulacan: { latitude: 14.7946, longitude: 120.8799 },
    makati: { latitude: 14.5547, longitude: 121.0244 },
  };

  it('assigns the nearer hub', () => {
    expect(assignNearestHub(14.8, 120.88, hubs)).toBe('bulacan');
    expect(assignNearestHub(14.55, 121.02, hubs)).toBe('makati');
  });
});
