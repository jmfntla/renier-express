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
 * Starts with a letter; then letters, digits, spaces and the punctuation a
 * name actually carries. Enough for "Ma. Cristina O'Brien-Santos" and for the
 * unit and branch numbers recipients really are identified by ("Store 5",
 * "Rm 302 Maria"), not enough for a URL or a script tag.
 *
 * Digits are deliberately allowed in the body but the name must still hold at
 * least two letters (PERSON_NAME_HAS_LETTERS), which is what keeps the
 * common mistake out: a phone number typed into the name field has no letters
 * at all. Banning digits outright looked stricter and only cost real
 * recipients their own names.
 */
export const PERSON_NAME_PATTERN =
  /^[A-Za-zÑñ][A-Za-zÑñ0-9 .,'#-]*[A-Za-zÑñ0-9.]$/;

/** A name is letters with things attached, not digits with a letter attached. */
export const PERSON_NAME_HAS_LETTERS = /[A-Za-zÑñ].*[A-Za-zÑñ]/;

export const PERSON_NAME_MESSAGE =
  "Name must start with a letter and contain at least two letters. Spaces, digits, apostrophes, hyphens and periods are allowed.";
export const PERSON_NAME_MIN_LENGTH = 2;
export const PERSON_NAME_MAX_LENGTH = 100;

export const ADDRESS_MIN_LENGTH = 5;
export const ADDRESS_MAX_LENGTH = 250;

export const ITEM_DESCRIPTION_MIN_LENGTH = 3;
export const ITEM_DESCRIPTION_MAX_LENGTH = 500;

/**
 * A rejected applicant reads this on their account status screen and fixes
 * their registration from it, so an empty or whitespace-only reason is refused
 * rather than leaving them with nothing to act on. The cap keeps it to a note,
 * not an essay.
 */
export const REJECTION_REASON_MAX_LENGTH = 500;
export const REJECTION_REASON_REQUIRED_MESSAGE =
  'Give the reason for rejecting this registration';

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
