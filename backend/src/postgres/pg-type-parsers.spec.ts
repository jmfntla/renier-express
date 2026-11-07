import { types } from 'pg';
import './pg.service';

/** `types.getTypeParser` is loosely typed; narrow it once for the assertions. */
const parserFor = (oid: number): ((value: string) => unknown) =>
  types.getTypeParser(oid) as (value: string) => unknown;

/**
 * Importing PgService registers the node-postgres type parsers the domain
 * types depend on. A regression guard: when TIMESTAMPTZ came back as a `Date`,
 * `GET /admin/members` blew up sorting profiles with `localeCompare`.
 */
describe('postgres type parsers', () => {
  it('parses NUMERIC into a number', () => {
    expect(parserFor(1700)('1234.50')).toBe(1234.5);
    expect(parserFor(1700)('1.255')).toBe(1.255);
  });

  it('parses TIMESTAMPTZ into an ISO string, not a Date', () => {
    const parsed = parserFor(1184)('2026-09-07 14:57:17.123+00');
    expect(typeof parsed).toBe('string');
    expect(parsed).toBe('2026-09-07T14:57:17.123Z');
  });

  it('parses TIMESTAMP into an ISO string, not a Date', () => {
    expect(typeof parserFor(1114)('2026-09-07 14:57:17')).toBe('string');
  });

  it('leaves DATE as its YYYY-MM-DD string, with no timezone shift', () => {
    expect(parserFor(1082)('2026-09-07')).toBe('2026-09-07');
  });

  it('keeps parsed timestamps sortable with localeCompare', () => {
    const parse = parserFor(1184);
    const rows = [
      parse('2026-09-07 10:00:00+00'),
      parse('2026-09-05 10:00:00+00'),
      parse('2026-09-06 10:00:00+00'),
    ] as string[];
    expect(() => rows.sort((a, b) => b.localeCompare(a))).not.toThrow();
    expect(rows[0]).toBe('2026-09-07T10:00:00.000Z');
  });
});
