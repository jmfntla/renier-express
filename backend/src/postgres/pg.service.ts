import {
  BadRequestException,
  Injectable,
  Logger,
  OnModuleDestroy,
} from '@nestjs/common';
import { Pool, QueryResult, QueryResultRow, types } from 'pg';
import {
  getTransactionClient,
  runInTransactionContext,
} from './transaction-context';

// NUMERIC (OID 1700) defaults to a string in node-postgres; the app models
// money as `number` (matching memory mode), so parse it back to a number.
// Safe at PHP amounts (2 decimals, well within float precision).
types.setTypeParser(1700, (value: string | null) =>
  value === null ? null : Number(value),
);

// TIMESTAMPTZ (1184) and TIMESTAMP (1114) default to a JS `Date`, but every
// timestamp in `store/types` is declared as an ISO `string` (matching memory
// mode) and callers sort them with `localeCompare` — which throws on a `Date`.
// Parse straight to the ISO string the domain types promise. The wire format is
// unchanged: this is exactly what `JSON.stringify` produced from those `Date`s.
const toIsoTimestamp = (value: string | null) =>
  value === null ? null : new Date(value).toISOString();
types.setTypeParser(1184, toIsoTimestamp);
types.setTypeParser(1114, toIsoTimestamp);

// DATE (1082) is modelled as a plain `YYYY-MM-DD` key. node-postgres turns it
// into a `Date` at *local* midnight, which slides to the previous day once
// re-serialized as UTC from any positive-offset zone (e.g. Asia/Manila). Keep
// the raw string the server already sent.
types.setTypeParser(1082, (value: string | null) => value);

// `invalid_text_representation`: Postgres raises this when a string that is
// not a uuid (or not a number, or not a date) is compared to a typed column.
// The string always came from the caller, so this is a client error, not a
// server fault — but as an unrecognized exception it reached the global filter
// and was reported as a 500. Route-level validation is the real guard; this is
// the net under it, so one unvalidated path id cannot bring the 500 back.
const INVALID_TEXT_REPRESENTATION = '22P02';

/**
 * Thin `pg.Pool` wrapper shared by every Postgres repository.
 *
 * The pool is created lazily on first query, so it is inert in memory mode
 * (where the Postgres repos are never instantiated and thus never query).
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

  /**
   * Runs on the active transaction's client when one is open for this request,
   * otherwise on the pool. Repositories need no knowledge of either.
   */
  async query<T extends QueryResultRow = QueryResultRow>(
    text: string,
    params?: readonly unknown[],
  ): Promise<QueryResult<T>> {
    const client = getTransactionClient();
    try {
      return await (client ?? this.pool).query<T>(text, params as unknown[]);
    } catch (error) {
      throw this.asClientErrorIfMalformedInput(error);
    }
  }

  /**
   * Returns a `BadRequestException` for a malformed-input error and the
   * original error for everything else. The driver's detail names the column
   * and the offending value, which the caller never sees, so keep it here in
   * the logs.
   */
  private asClientErrorIfMalformedInput(error: unknown): unknown {
    const code = (error as { code?: unknown } | null)?.code;
    if (code !== INVALID_TEXT_REPRESENTATION) {
      return error;
    }
    this.logger.warn(
      `Rejected a malformed value for a typed column: ${
        error instanceof Error ? error.message : String(error)
      }`,
    );
    return new BadRequestException('That link is not valid.');
  }

  /**
   * Runs `fn` inside a single transaction, rolling back on any error. Every
   * repository call made while `fn` is on the stack joins that transaction.
   * Nesting joins the outer transaction rather than opening a second one, so a
   * transactional method stays correct when called from another.
   */
  async withTransaction<T>(fn: () => Promise<T>): Promise<T> {
    if (getTransactionClient()) {
      return fn();
    }

    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const result = await runInTransactionContext(client, fn);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  /**
   * Serializes everyone working on `key` for the rest of the transaction.
   * Used for check-then-act sequences (daily capacity) that no constraint can
   * express. Released automatically at COMMIT or ROLLBACK.
   */
  async lockKey(key: string): Promise<void> {
    if (!getTransactionClient()) {
      throw new Error('lockKey must be called inside a transaction');
    }
    await this.query('SELECT pg_advisory_xact_lock(hashtext($1))', [key]);
  }

  async onModuleDestroy(): Promise<void> {
    if (this._pool) {
      await this._pool.end();
      this._pool = undefined;
    }
  }
}
