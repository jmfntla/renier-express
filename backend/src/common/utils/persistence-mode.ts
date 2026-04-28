import { ConfigService } from '@nestjs/config';

export type PersistenceMode = 'memory' | 'supabase';

export function resolvePersistenceMode(
  configService: ConfigService,
): PersistenceMode {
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
