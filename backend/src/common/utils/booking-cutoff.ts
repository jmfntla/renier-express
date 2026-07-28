import {
  addDaysToDateKey,
  philippineDateKey,
  philippineMinutesOfDay,
} from './philippine-time';

/**
 * Daily booking cutoff (admin-configurable business setting).
 *
 * Bookings for the next delivery day close at the cutoff (default 20:00 PH):
 * before the cutoff the earliest bookable pickup date is tomorrow; after it,
 * the day after tomorrow.
 */
export function parseCutoffMinutes(cutoffTime: string): number | undefined {
  const match = /^(\d{1,2}):(\d{2})$/.exec((cutoffTime ?? '').trim());
  if (!match) {
    return undefined;
  }
  const hours = Number(match[1]);
  const minutes = Number(match[2]);
  if (hours > 23 || minutes > 59) {
    return undefined;
  }
  return hours * 60 + minutes;
}

export function isPastDailyCutoff(
  cutoffTime: string,
  now: Date = new Date(),
): boolean {
  const cutoffMinutes = parseCutoffMinutes(cutoffTime);
  if (cutoffMinutes === undefined) {
    return false;
  }
  return philippineMinutesOfDay(now) >= cutoffMinutes;
}

export function earliestBookablePickupDate(
  cutoffTime: string,
  now: Date = new Date(),
): string {
  const today = philippineDateKey(now);
  return addDaysToDateKey(today, isPastDailyCutoff(cutoffTime, now) ? 2 : 1);
}
