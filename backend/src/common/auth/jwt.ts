import * as jwt from 'jsonwebtoken';

/**
 * Backend-issued JWTs for self-hosted (postgres) auth. HS256 over `JWT_SECRET`.
 * Stateless: the guard verifies the signature and loads the profile by `sub`.
 * No DI so both the auth service and the guard can use it directly.
 */
const DEFAULT_EXPIRES_SECONDS = 30 * 24 * 60 * 60; // 30 days

function secret(): string {
  const value = process.env.JWT_SECRET;
  if (!value) {
    throw new Error('JWT_SECRET is required when PERSISTENCE_MODE=postgres');
  }
  return value;
}

function expiresInSeconds(): number {
  const raw = process.env.JWT_EXPIRES_SECONDS;
  const parsed = raw ? Number(raw) : NaN;
  return Number.isFinite(parsed) && parsed > 0
    ? parsed
    : DEFAULT_EXPIRES_SECONDS;
}

/**
 * `tv` carries the profile's token version. The guard compares it to the
 * stored value, so bumping that value invalidates every token already issued
 * — logout-everywhere, password change and suspension take effect at once
 * instead of waiting out the token's 30-day lifetime.
 */
export function signAuthToken(
  profileId: string,
  tokenVersion = 0,
): {
  token: string;
  expiresAt: number;
} {
  const token = jwt.sign({ sub: profileId, tv: tokenVersion }, secret(), {
    expiresIn: expiresInSeconds(),
  });
  const decoded = jwt.decode(token) as { exp?: number } | null;
  return { token, expiresAt: decoded?.exp ?? 0 };
}

export function verifyAuthToken(
  token: string,
): { sub: string; tokenVersion: number } | null {
  try {
    const payload = jwt.verify(token, secret()) as {
      sub?: unknown;
      tv?: unknown;
    };
    if (typeof payload.sub !== 'string') {
      return null;
    }
    return {
      sub: payload.sub,
      // Tokens issued before versioning existed carry no `tv`; treat them as
      // version 0 so they keep working until their natural expiry.
      tokenVersion: typeof payload.tv === 'number' ? payload.tv : 0,
    };
  } catch {
    return null;
  }
}
