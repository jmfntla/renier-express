import { ConfigService } from '@nestjs/config';

export type PersistenceMode = 'memory' | 'postgres';

/**
 * Resolves the backing store.
 *
 * `PERSISTENCE_MODE=postgres|memory`. Postgres is the deployment target;
 * memory exists for tests and local demos and refuses to start in production.
 *
 * The legacy `supabase` mode was removed once the migration to self-hosted
 * Postgres completed. A deployment still setting it would silently fall back
 * to the in-memory store — plaintext passwords, state lost on restart — so it
 * is rejected loudly instead.
 */
export function resolvePersistenceMode(
  configService: ConfigService,
): PersistenceMode {
  const explicit = configService
    .get<string>('PERSISTENCE_MODE')
    ?.toString()
    .trim()
    .toLowerCase();

  if (explicit === 'postgres' || explicit === 'memory') {
    return explicit;
  }

  if (explicit === 'supabase') {
    throw new Error(
      'PERSISTENCE_MODE=supabase is no longer supported. This deployment runs ' +
        'on self-hosted Postgres — set PERSISTENCE_MODE=postgres and provide ' +
        'DATABASE_URL and JWT_SECRET.',
    );
  }

  if (explicit) {
    throw new Error(
      `Unknown PERSISTENCE_MODE "${explicit}". Use "postgres" or "memory".`,
    );
  }

  // Legacy flag, kept so existing local setups and tests are unchanged.
  const raw = configService.get<string>('USE_IN_MEMORY_STORE');
  if (raw === undefined) {
    return 'memory';
  }
  const normalized = raw.toString().trim().toLowerCase();
  if (['false', '0', 'no', 'off'].includes(normalized)) {
    return 'postgres';
  }
  return 'memory';
}
