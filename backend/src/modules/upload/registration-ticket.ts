import { createHmac, timingSafeEqual } from 'crypto';

/**
 * A short-lived ticket that authorizes one pre-auth ID-photo upload.
 *
 * The DCPH ID upload has to work before an account exists, so it cannot use
 * the normal auth guard. Leaving it fully open meant anyone on the internet
 * could push 5 MB files into object storage indefinitely. A ticket keeps the
 * endpoint usable by the registration flow while making anonymous bulk upload
 * require a deliberate extra round trip that is itself rate limited.
 *
 * Stateless on purpose: an HMAC over an expiry, keyed by `JWT_SECRET`. There
 * is nothing to store and nothing to clean up.
 */
const TICKET_TTL_MS = 10 * 60 * 1000;

function secret(): string {
  const value = process.env.JWT_SECRET;
  if (!value) {
    throw new Error('JWT_SECRET is required to issue registration tickets');
  }
  return value;
}

function sign(expiresAt: number): string {
  return createHmac('sha256', secret())
    .update(`registration-upload:${expiresAt}`)
    .digest('hex');
}

export function issueRegistrationUploadTicket(): {
  ticket: string;
  expiresAt: number;
} {
  const expiresAt = Date.now() + TICKET_TTL_MS;
  return { ticket: `${expiresAt}.${sign(expiresAt)}`, expiresAt };
}

export function isValidRegistrationUploadTicket(
  ticket: string | undefined,
): boolean {
  if (!ticket) {
    return false;
  }

  const [rawExpiry, signature] = ticket.split('.');
  const expiresAt = Number(rawExpiry);
  if (!Number.isFinite(expiresAt) || !signature) {
    return false;
  }
  if (expiresAt < Date.now()) {
    return false;
  }

  const expected = Buffer.from(sign(expiresAt));
  const provided = Buffer.from(signature);
  if (expected.length !== provided.length) {
    return false;
  }
  return timingSafeEqual(expected, provided);
}
