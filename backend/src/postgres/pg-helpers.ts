/**
 * Builds a parameterized `SET col = $n, ...` clause from a snake_cased patch
 * object, returning the clause plus the ordered values. `startIndex` is the
 * first placeholder number (1-based).
 */
export function buildSet(
  patch: Record<string, unknown>,
  startIndex = 1,
): { clause: string; values: unknown[] } {
  const cols = Object.keys(patch);
  const clause = cols
    .map((col, i) => `${col} = $${startIndex + i}`)
    .join(', ');
  return { clause, values: cols.map((col) => patch[col]) };
}

/**
 * Postgres `DATE` columns are returned as JS `Date` objects by node-postgres;
 * the app models them as `YYYY-MM-DD` strings. Normalize either form.
 */
export function toDateKey(value: string | Date): string {
  return value instanceof Date
    ? value.toISOString().slice(0, 10)
    : value.slice(0, 10);
}
