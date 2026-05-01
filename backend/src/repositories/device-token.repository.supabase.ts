import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { DeviceToken } from '../store/types';
import {
  DeviceTokenRepository,
  UpsertDeviceTokenInput,
} from './device-token.repository';

interface DeviceTokenRow {
  id: string;
  test_run_id: string | null;
  profile_id: string;
  token: string;
  platform: 'android' | 'ios' | 'web';
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

function rowToDeviceToken(row: DeviceTokenRow): DeviceToken {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    profileId: row.profile_id,
    token: row.token,
    platform: row.platform,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

@Injectable()
export class SupabaseDeviceTokenRepository extends DeviceTokenRepository {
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

  async upsert(input: UpsertDeviceTokenInput): Promise<DeviceToken> {
    const { data, error } = await this.client
      .from('device_tokens')
      .upsert(
        {
          profile_id: input.profileId,
          test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
          token: input.token,
          platform: input.platform,
          is_active: true,
          updated_at: new Date().toISOString(),
        },
        { onConflict: 'profile_id,token' },
      )
      .select('*')
      .single<DeviceTokenRow>();

    if (error || !data) {
      throw new InternalServerErrorException(
        `upsert device token: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToDeviceToken(data);
  }

  async listForProfile(profileId: string): Promise<DeviceToken[]> {
    const { data, error } = await this.client
      .from('device_tokens')
      .select('*')
      .eq('profile_id', profileId)
      .eq('is_active', true)
      .returns<DeviceTokenRow[]>();

    if (error) {
      throw new InternalServerErrorException(
        `list device tokens: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToDeviceToken);
  }
}
