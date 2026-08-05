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
  return Number.isFinite(parsed) && parsed > 0 ? parsed : DEFAULT_EXPIRES_SECONDS;
}

export function signAuthToken(profileId: string): {
  token: string;
  expiresAt: number;
} {
  const token = jwt.sign({ sub: profileId }, secret(), {
    expiresIn: expiresInSeconds(),
  });
  const decoded = jwt.decode(token) as { exp?: number } | null;
  return { token, expiresAt: decoded?.exp ?? 0 };
}

export function verifyAuthToken(token: string): { sub: string } | null {
  try {
    const payload = jwt.verify(token, secret()) as { sub?: unknown };
    return typeof payload.sub === 'string' ? { sub: payload.sub } : null;
  } catch {
    return null;
  }
}
