/**
 * One place for the shape of user-supplied strings and numbers.
 *
 * The DTOs used to state the same rules in different words, or not at all:
 * `recipientContact` was a bare `@IsString()`, so `"asdf"` and a 400-character
 * paragraph both reached the database, and only the mobile form stood between
 * them and a rider trying to call the number. Validation that lives only in the
 * client is validation an HTTP client skips, so the rules live here and the
 * mobile validators mirror them.
 */

/** `09XXXXXXXXX` — the only mobile format Philippine carriers issue. */
export const PHILIPPINE_MOBILE_PATTERN = /^09\d{9}$/;
export const PHILIPPINE_MOBILE_MESSAGE =
  'Contact number must be 11 digits starting with 09 (e.g. 09171234567)';

/**
 * Letters, spaces, apostrophes, hyphens and periods: enough for "Ma. Cristina
 * O'Brien-Santos", not enough for a URL, a script tag, or a row of digits.
 */
export const PERSON_NAME_PATTERN = /^[A-Za-zÑñ][A-Za-zÑñ .'-]*[A-Za-zÑñ.]$/;
export const PERSON_NAME_MESSAGE =
  "Name must use letters only. Spaces, apostrophes, hyphens and periods are allowed.";
export const PERSON_NAME_MIN_LENGTH = 2;
export const PERSON_NAME_MAX_LENGTH = 100;

export const ADDRESS_MIN_LENGTH = 5;
export const ADDRESS_MAX_LENGTH = 250;

export const ITEM_DESCRIPTION_MIN_LENGTH = 3;
export const ITEM_DESCRIPTION_MAX_LENGTH = 500;

/**
 * A single parcel's declared value. High enough not to get in a real sender's
 * way, low enough that a stray keypress ("150000000") is caught here rather
 * than by a rider holding an impossible amount of cash.
 */
export const COD_AMOUNT_MAX = 1_000_000;

/**
 * Whitespace is not content. Trimming in the DTO rather than the service means
 * `"   "` fails `@MinLength` instead of being stored as a blank recipient name.
 */
export function trimmedString({ value }: { value: unknown }): unknown {
  return typeof value === 'string' ? value.trim() : value;
}

/** Collapses runs of whitespace so a pasted multi-line address compares cleanly. */
export function normalizeAddress(value: string): string {
  return value
    .trim()
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .replace(/[.,]+/g, '');
}
