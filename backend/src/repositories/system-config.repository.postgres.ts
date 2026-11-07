import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { SystemConfigRepository } from './system-config.repository';

interface SystemConfigRow {
  key: string;
  value: unknown;
}

@Injectable()
export class PostgresSystemConfigRepository extends SystemConfigRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async getAll(): Promise<Record<string, unknown>> {
    const { rows } = await this.pg.query<SystemConfigRow>(
      'SELECT key, value FROM system_config',
    );
    const out: Record<string, unknown> = {};
    for (const row of rows) {
      out[row.key] = row.value;
    }
    return out;
  }

  async getMany(keys: string[]): Promise<Record<string, unknown>> {
    const { rows } = await this.pg.query<SystemConfigRow>(
      'SELECT key, value FROM system_config WHERE key = ANY($1)',
      [keys],
    );
    return Object.fromEntries(rows.map((row) => [row.key, row.value]));
  }

  async set(key: string, value: unknown): Promise<void> {
    // value is JSONB NOT NULL; never persist null/undefined. Stringify + cast
    // so arrays are stored as JSON, not misread as a Postgres array literal.
    if (value === null || value === undefined) {
      return;
    }
    await this.pg.query(
      `INSERT INTO system_config (key, value, updated_at)
       VALUES ($1, $2::jsonb, now())
       ON CONFLICT (key) DO UPDATE SET value = $2::jsonb, updated_at = now()`,
      [key, JSON.stringify(value)],
    );
  }
}
