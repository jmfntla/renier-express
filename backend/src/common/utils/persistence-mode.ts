import { ConfigService } from '@nestjs/config';

export type PersistenceMode = 'memory' | 'supabase' | 'postgres';

/**
 * Resolves the backing store.
 *
 * Preferred: `PERSISTENCE_MODE=memory|supabase|postgres`.
 * Backward-compatible fallback (kept so existing deployments/tests are
 * unchanged): when `PERSISTENCE_MODE` is unset, `USE_IN_MEMORY_STORE=false`
 * selects `supabase`, anything else selects `memory`.
 */
export function resolvePersistenceMode(
  configService: ConfigService,
): PersistenceMode {
  const explicit = configService
    .get<string>('PERSISTENCE_MODE')
    ?.toString()
    .trim()
    .toLowerCase();
  if (explicit === 'postgres' || explicit === 'supabase' || explicit === 'memory') {
    return explicit;
  }

  const raw = configService.get<string>('USE_IN_MEMORY_STORE');
  if (raw === undefined) {
    return 'memory';
  }
  const normalized = raw.toString().trim().toLowerCase();
  if (['false', '0', 'no', 'off'].includes(normalized)) {
    return 'supabase';
  }
  return 'memory';
}
