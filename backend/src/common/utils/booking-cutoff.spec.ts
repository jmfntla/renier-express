import {
  earliestBookablePickupDate,
  isPastDailyCutoff,
  parseCutoffMinutes,
} from './booking-cutoff';
import {
  addDaysToDateKey,
  philippineDateKey,
} from './philippine-time';

// 2026-07-04T10:00 PH = 02:00 UTC
const morningPh = new Date('2026-07-04T02:00:00.000Z');
// 2026-07-04T21:30 PH = 13:30 UTC
const eveningPh = new Date('2026-07-04T13:30:00.000Z');

describe('booking cutoff', () => {
  it('parses valid HH:mm cutoffs and rejects malformed values', () => {
    expect(parseCutoffMinutes('20:00')).toBe(1200);
    expect(parseCutoffMinutes('8:30')).toBe(510);
    expect(parseCutoffMinutes('24:00')).toBeUndefined();
    expect(parseCutoffMinutes('20:61')).toBeUndefined();
    expect(parseCutoffMinutes('bogus')).toBeUndefined();
    expect(parseCutoffMinutes('')).toBeUndefined();
  });

  it('detects whether Philippine wall-clock time is past the cutoff', () => {
    expect(isPastDailyCutoff('20:00', morningPh)).toBe(false);
    expect(isPastDailyCutoff('20:00', eveningPh)).toBe(true);
    expect(isPastDailyCutoff('09:59', morningPh)).toBe(true);
    // Malformed cutoff falls back to "not past" so booking is never blocked
    // by a bad setting.
    expect(isPastDailyCutoff('nonsense', eveningPh)).toBe(false);
  });

  it('allows next-day pickup before the cutoff', () => {
    expect(earliestBookablePickupDate('20:00', morningPh)).toBe(
      addDaysToDateKey(philippineDateKey(morningPh), 1),
    );
  });

  it('defers to the day after tomorrow once the cutoff has passed', () => {
    expect(earliestBookablePickupDate('20:00', eveningPh)).toBe(
      addDaysToDateKey(philippineDateKey(eveningPh), 2),
    );
  });
});
