import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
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
    isActive: row.is_active,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

@Injectable()
export class PostgresDeviceTokenRepository extends DeviceTokenRepository {
  async deleteForProfile(profileId: string): Promise<void> {
    await this.pg.query('DELETE FROM device_tokens WHERE profile_id = $1', [
      profileId,
    ]);
  }

  constructor(private readonly pg: PgService) {
    super();
  }

  async upsert(input: UpsertDeviceTokenInput): Promise<DeviceToken> {
    const { rows } = await this.pg.query<DeviceTokenRow>(
      `INSERT INTO device_tokens (profile_id, test_run_id, token, platform, is_active, updated_at)
       VALUES ($1,$2,$3,$4,true, now())
       ON CONFLICT (profile_id, token)
       DO UPDATE SET platform = EXCLUDED.platform, is_active = true, updated_at = now()
       RETURNING *`,
      [
        input.profileId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.token,
        input.platform,
      ],
    );
    return rowToDeviceToken(rows[0]);
  }

  async deactivate(token: string): Promise<void> {
    await this.pg.query(
      'UPDATE device_tokens SET is_active = false, updated_at = now() WHERE token = $1',
      [token],
    );
  }

  async deactivateForOtherProfiles(
    token: string,
    ownerProfileId: string,
  ): Promise<void> {
    await this.pg.query(
      `UPDATE device_tokens SET is_active = false, updated_at = now()
       WHERE token = $1 AND profile_id <> $2 AND is_active = true`,
      [token, ownerProfileId],
    );
  }

  async deactivateForProfile(profileId: string, token: string): Promise<void> {
    await this.pg.query(
      `UPDATE device_tokens SET is_active = false, updated_at = now()
       WHERE profile_id = $1 AND token = $2 AND is_active = true`,
      [profileId, token],
    );
  }

  async listAllForProfile(profileId: string): Promise<DeviceToken[]> {
    const { rows } = await this.pg.query<DeviceTokenRow>(
      'SELECT * FROM device_tokens WHERE profile_id = $1', [profileId],
    );
    return rows.map(rowToDeviceToken);
  }

  async listForProfile(profileId: string): Promise<DeviceToken[]> {
    const { rows } = await this.pg.query<DeviceTokenRow>(
      'SELECT * FROM device_tokens WHERE profile_id = $1 AND is_active = true',
      [profileId],
    );
    return rows.map(rowToDeviceToken);
  }

  async countActive(): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      'SELECT count(*)::int AS count FROM device_tokens WHERE is_active = true',
    );
    return rows[0]?.count ?? 0;
  }

  async countExpired(cutoff: string): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      'SELECT count(*)::int AS count FROM device_tokens WHERE updated_at < $1',
      [cutoff],
    );
    return rows[0].count;
  }

  async pruneExpired(cutoff: string, limit: number): Promise<number> {
    const { rowCount } = await this.pg.query(
      `DELETE FROM device_tokens WHERE id IN (SELECT id FROM device_tokens
       WHERE updated_at < $1 ORDER BY id LIMIT $2 FOR UPDATE SKIP LOCKED)`,
      [cutoff, Math.min(limit, 500)],
    );
    return rowCount ?? 0;
  }
}
