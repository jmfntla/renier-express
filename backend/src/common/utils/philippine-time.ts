const PHILIPPINE_OFFSET_MS = 8 * 60 * 60 * 1000;

function pad(value: number): string {
  return String(value).padStart(2, '0');
}

function shiftedToPhilippineWallClock(date: Date): Date {
  return new Date(date.getTime() + PHILIPPINE_OFFSET_MS);
}

export function philippineDateKey(date: Date = new Date()): string {
  const shifted = shiftedToPhilippineWallClock(date);
  return [
    shifted.getUTCFullYear(),
    pad(shifted.getUTCMonth() + 1),
    pad(shifted.getUTCDate()),
  ].join('-');
}

export function addDaysToDateKey(dateKey: string, days: number): string {
  const [year, month, day] = dateKey.split('-').map((value) => Number(value));
  const date = new Date(Date.UTC(year, month - 1, day));
  date.setUTCDate(date.getUTCDate() + days);
  return [
    date.getUTCFullYear(),
    pad(date.getUTCMonth() + 1),
    pad(date.getUTCDate()),
  ].join('-');
}

export function philippineDayRangeUtc(dateKey: string): {
  start: Date;
  end: Date;
} {
  const [year, month, day] = dateKey.split('-').map((value) => Number(value));
  const start = new Date(Date.UTC(year, month - 1, day) - PHILIPPINE_OFFSET_MS);
  const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
  return { start, end };
}

export function matchesPhilippineDate(
  rawIso: string | undefined,
  dateKey: string,
): boolean {
  if (!rawIso) {
    return false;
  }
  const parsed = new Date(rawIso);
  if (Number.isNaN(parsed.getTime())) {
    return false;
  }
  return philippineDateKey(parsed) === dateKey;
}

export function philippineDayOfWeek(date: Date = new Date()): number {
  return shiftedToPhilippineWallClock(date).getUTCDay();
}

export function philippineHourOfDay(date: Date = new Date()): number {
  return shiftedToPhilippineWallClock(date).getUTCHours();
}

export function philippineMinutesOfDay(date: Date = new Date()): number {
  const shifted = shiftedToPhilippineWallClock(date);
  return shifted.getUTCHours() * 60 + shifted.getUTCMinutes();
}
