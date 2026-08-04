import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { SystemConfigRepository } from './system-config.repository';

interface SystemConfigRow {
  key: string;
  value: unknown;
}

@Injectable()
export class SupabaseSystemConfigRepository extends SystemConfigRepository {
  constructor(private readonly supabase: SupabaseService) {
    super();
    if (!supabase.client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }
  }

  private get client(): SupabaseClient {
    return this.supabase.client!;
  }

  async getAll(): Promise<Record<string, unknown>> {
    const { data, error } = await this.client
      .from('system_config')
      .select('key, value')
      .returns<SystemConfigRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list system_config: ${error.message}`,
      );
    }
    const out: Record<string, unknown> = {};
    for (const row of data ?? []) {
      out[row.key] = row.value;
    }
    return out;
  }

  async set(key: string, value: unknown): Promise<void> {
    // The value column is JSONB NOT NULL; never persist null/undefined.
    if (value === null || value === undefined) {
      return;
    }
    const { error } = await this.client.from('system_config').upsert(
      { key, value, updated_at: new Date().toISOString() },
      { onConflict: 'key' },
    );
    if (error) {
      throw new InternalServerErrorException(
        `upsert system_config (${key}): ${error.message}`,
      );
    }
  }
}
