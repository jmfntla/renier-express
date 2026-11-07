import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { AuthCode, AuthCodePurpose } from '../store/types';
import {
  AuthCodeRepository,
  CreateAuthCodeInput,
} from './auth-code.repository';

interface AuthCodeRow {
  id: string;
  profile_id: string;
  purpose: AuthCodePurpose;
  code_hash: string;
  target_email: string;
  expires_at: string;
  attempts: number;
  consumed_at: string | null;
  created_at: string;
}

function rowToAuthCode(row: AuthCodeRow): AuthCode {
  return {
    id: row.id,
    profileId: row.profile_id,
    purpose: row.purpose,
    codeHash: row.code_hash,
    targetEmail: row.target_email,
    expiresAt: row.expires_at,
    attempts: row.attempts,
    consumedAt: row.consumed_at ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresAuthCodeRepository extends AuthCodeRepository {
  async deleteForProfile(profileId: string): Promise<void> {
    await this.pg.query('DELETE FROM auth_codes WHERE profile_id = $1', [
      profileId,
    ]);
  }

  constructor(private readonly pg: PgService) {
    super();
  }

  async create(input: CreateAuthCodeInput): Promise<AuthCode> {
    const { rows } = await this.pg.query<AuthCodeRow>(
      `INSERT INTO auth_codes
         (profile_id, purpose, code_hash, target_email, expires_at)
       VALUES ($1,$2,$3,$4,$5) RETURNING *`,
      [
        input.profileId,
        input.purpose,
        input.codeHash,
        input.targetEmail,
        input.expiresAt,
      ],
    );
    return rowToAuthCode(rows[0]);
  }

  async findLatest(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<AuthCode | undefined> {
    const { rows } = await this.pg.query<AuthCodeRow>(
      `SELECT * FROM auth_codes
       WHERE profile_id = $1 AND purpose = $2
       ORDER BY created_at DESC LIMIT 1`,
      [profileId, purpose],
    );
    return rows[0] ? rowToAuthCode(rows[0]) : undefined;
  }

  async findLive(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<AuthCode | undefined> {
    const { rows } = await this.pg.query<AuthCodeRow>(
      `SELECT * FROM auth_codes
       WHERE profile_id = $1 AND purpose = $2
         AND consumed_at IS NULL AND expires_at > now()
       ORDER BY created_at DESC LIMIT 1`,
      [profileId, purpose],
    );
    return rows[0] ? rowToAuthCode(rows[0]) : undefined;
  }

  async recordAttempt(id: string): Promise<number> {
    const { rows } = await this.pg.query<{ attempts: number }>(
      'UPDATE auth_codes SET attempts = attempts + 1 WHERE id = $1 RETURNING attempts',
      [id],
    );
    return rows[0]?.attempts ?? 0;
  }

  async consume(id: string): Promise<void> {
    await this.pg.query(
      'UPDATE auth_codes SET consumed_at = now() WHERE id = $1',
      [id],
    );
  }

  async invalidateAll(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<void> {
    await this.pg.query(
      `UPDATE auth_codes SET consumed_at = now()
       WHERE profile_id = $1 AND purpose = $2 AND consumed_at IS NULL`,
      [profileId, purpose],
    );
  }

  async countExpired(cutoff: string): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      'SELECT count(*)::int AS count FROM auth_codes WHERE expires_at < $1',
      [cutoff],
    );
    return rows[0].count;
  }

  async pruneExpired(cutoff: string, limit: number): Promise<number> {
    const { rowCount } = await this.pg.query(
      `DELETE FROM auth_codes WHERE id IN (SELECT id FROM auth_codes
       WHERE expires_at < $1 ORDER BY id LIMIT $2 FOR UPDATE SKIP LOCKED)`,
      [cutoff, Math.min(limit, 500)],
    );
    return rowCount ?? 0;
  }
}
