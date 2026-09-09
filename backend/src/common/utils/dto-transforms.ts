/**
 * `@Transform` callbacks receive `unknown`, and returning it as such is what
 * keeps the DTOs free of implicit `any`. Validation still runs afterwards, so
 * a non-string value passes through untouched and is rejected by the
 * validator with its own message rather than throwing here.
 */

/** Trims surrounding whitespace and lowercases — the shape emails are stored in. */
export function normalizeEmail(value: unknown): unknown {
  return typeof value === 'string' ? value.trim().toLowerCase() : value;
}

/** Strips all whitespace, so "048 213" and "048213" are the same code. */
export function stripWhitespace(value: unknown): unknown {
  return typeof value === 'string' ? value.replace(/\s/g, '') : value;
}
