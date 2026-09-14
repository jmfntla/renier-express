import { createPrivateKey } from 'node:crypto';

/**
 * Why this string is not a usable RSA signing key, or `null` if it is.
 *
 * firebase-admin's `cert()` checks only that the private key is a non-empty
 * string — it never parses it. So a mangled PEM builds a messaging client that
 * reports itself configured and then fails on every single send, when it tries
 * to sign the JWT it exchanges for an access token. Parsing it up front is what
 * moves that failure back to boot, where it is attributable and visible on
 * `GET /admin/notifications/status`.
 *
 * The returned message never quotes the key. It does name the two shapes that
 * actually turn up, both from pasting into a Railway variable: a value wrapped
 * in more than one layer of quotes, and one whose newline escapes did not
 * survive the paste.
 */
export function privateKeyProblem(privateKey: string): string | null {
  try {
    createPrivateKey(privateKey);
    return null;
  } catch {
    const trimmed = privateKey.trim();

    if (!trimmed.startsWith('-----BEGIN')) {
      return (
        'does not start with a PEM header, so it is probably wrapped in an ' +
        'extra layer of quoting — a value stored as "\\"-----BEGIN...\\"" ' +
        'arrives with the escaped quotes still attached. After the \\n ' +
        'unescaping and the single surrounding quote are stripped, what is ' +
        'left must begin with -----BEGIN PRIVATE KEY-----'
      );
    }

    if (!trimmed.includes('\n')) {
      return (
        'is a single line with no newlines, so its \\n escapes did not ' +
        'survive being pasted. See docs/workflow/PUSH-NOTIFICATIONS.md'
      );
    }

    return (
      'has a PEM header and newlines but still will not parse as a private ' +
      'key — check that no characters were dropped or re-wrapped in transit'
    );
  }
}
