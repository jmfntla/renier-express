import { Injectable, Logger, OnModuleDestroy } from '@nestjs/common';
import { Pool, PoolClient, QueryResult, QueryResultRow, types } from 'pg';

// NUMERIC (OID 1700) defaults to a string in node-postgres; the app models
// money as `number` (matching memory mode), so parse it back to a number.
// Safe at PHP amounts (2 decimals, well within float precision).
types.setTypeParser(1700, (value: string | null) =>
  value === null ? null : Number(value),
);

/**
 * Thin `pg.Pool` wrapper shared by every Postgres repository.
 *
 * The pool is created lazily on first query, so it is inert in memory/supabase
 * mode (where the Postgres repos are never instantiated and thus never query).
 * Connection comes from `DATABASE_URL`; `PG_SSL=require` opts into TLS for
 * connections over a public proxy (Railway's private network needs none).
 */
@Injectable()
export class PgService implements OnModuleDestroy {
  private readonly logger = new Logger(PgService.name);
  private _pool?: Pool;

  get pool(): Pool {
    if (!this._pool) {
      const connectionString = process.env.DATABASE_URL;
      if (!connectionString) {
        throw new Error(
          'DATABASE_URL is required when PERSISTENCE_MODE=postgres',
        );
      }
      this._pool = new Pool({
        connectionString,
        max: Number(process.env.PG_POOL_MAX ?? 8),
        idleTimeoutMillis: 30_000,
        connectionTimeoutMillis: 10_000,
        ssl:
          process.env.PG_SSL === 'require'
            ? { rejectUnauthorized: false }
            : undefined,
      });
      this._pool.on('error', (error) => {
        this.logger.error(`Idle Postgres client error: ${error.message}`);
      });
    }
    return this._pool;
  }

  query<T extends QueryResultRow = QueryResultRow>(
    text: string,
    params?: readonly unknown[],
  ): Promise<QueryResult<T>> {
    return this.pool.query<T>(text, params as unknown[]);
  }

  /** Runs `fn` inside a single transaction, rolling back on any error. */
  async withTransaction<T>(fn: (client: PoolClient) => Promise<T>): Promise<T> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const result = await fn(client);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  async onModuleDestroy(): Promise<void> {
    if (this._pool) {
      await this._pool.end();
      this._pool = undefined;
    }
  }
}
