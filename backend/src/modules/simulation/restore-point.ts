import { PgService } from '../../postgres/pg.service';

/**
 * Thin typed wrapper over the restore-point functions in
 * `db/migrations/0011_simulation_restore_points.sql`.
 *
 * The logic lives in SQL rather than here on purpose. A rollback has to replay
 * thousands of journal entries in strict reverse order inside one transaction
 * with foreign-key triggers suspended; doing that from Node would mean a
 * round trip per row and a transaction held open across all of them. Keeping
 * it in the database also lets `test/postgres/simulation-restore-point.pg-spec.ts`
 * exercise it against a real Postgres without standing up the Nest container.
 */

export type RestorePointStatus = 'open' | 'rolled_back' | 'released';

export interface RestorePoint {
  id: string;
  label: string;
  status: RestorePointStatus;
  openedBy?: string;
  openedAt: string;
  closedBy?: string;
  closedAt?: string;
  /** The simulated-clock offset at the moment the window opened. */
  clockOffsetMs: number;
  /** Entries still in the journal. Only meaningful while the window is open. */
  journaledRows: number;
  /** How many entries the rollback applied. Null until it has run. */
  revertedRows?: number;
}

export interface RollbackResult {
  reverted: number;
  counts: Record<string, number>;
  /**
   * False when the connection lacked the privilege to suspend foreign-key
   * triggers for the restore. The rollback still ran; the caller should say so,
   * because a journal that interleaves parents and children may have been
   * only partly applied before failing.
   */
  foreignKeysSuspended: boolean;
}

interface RestorePointRow {
  id: string;
  label: string;
  status: RestorePointStatus;
  opened_by: string | null;
  opened_at: string;
  closed_by: string | null;
  closed_at: string | null;
  clock_offset_ms: string | number;
  reverted_rows: string | number | null;
  journaled_rows: string | number;
}

/**
 * `clock_offset_ms` and the counts are BIGINT, which node-postgres hands back
 * as a string to avoid losing precision past 2^53. Every value here is a row
 * count or a millisecond offset, both far below that.
 */
function toNumber(value: string | number | null): number | undefined {
  if (value === null || value === undefined) {
    return undefined;
  }
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : undefined;
}

function rowToRestorePoint(row: RestorePointRow): RestorePoint {
  return {
    id: row.id,
    label: row.label,
    status: row.status,
    openedBy: row.opened_by ?? undefined,
    openedAt: row.opened_at,
    closedBy: row.closed_by ?? undefined,
    closedAt: row.closed_at ?? undefined,
    clockOffsetMs: toNumber(row.clock_offset_ms) ?? 0,
    journaledRows: toNumber(row.journaled_rows) ?? 0,
    revertedRows: toNumber(row.reverted_rows),
  };
}

/**
 * The live journal size is counted per restore point rather than stored on it.
 * A counter column would need updating from the row trigger, which turns every
 * write in the window into a write to the same single row — a serialization
 * point on exactly the path that has to stay cheap.
 */
const SELECT_POINTS = `
  SELECT p.*,
         COALESCE(j.rows, 0) AS journaled_rows
    FROM simulation_restore_points p
    LEFT JOIN (
      SELECT restore_point_id, count(*) AS rows
        FROM simulation_journal
       GROUP BY restore_point_id
    ) j ON j.restore_point_id = p.id
`;

export async function openRestorePoint(
  pg: PgService,
  label: string,
  actor: string,
  clockOffsetMs: number,
): Promise<RestorePoint> {
  const { rows } = await pg.query<{ id: string }>(
    'SELECT renier_sim_open_restore_point($1, $2, $3) AS id',
    [label, actor, Math.trunc(clockOffsetMs)],
  );
  const id = rows[0]?.id;
  if (!id) {
    throw new Error('Opening the restore point returned no id.');
  }
  const created = await getRestorePoint(pg, id);
  if (!created) {
    throw new Error('The restore point disappeared immediately after opening.');
  }
  return created;
}

export async function getRestorePoint(
  pg: PgService,
  id: string,
): Promise<RestorePoint | undefined> {
  const { rows } = await pg.query<RestorePointRow>(
    `${SELECT_POINTS} WHERE p.id = $1`,
    [id],
  );
  return rows[0] ? rowToRestorePoint(rows[0]) : undefined;
}

export async function getOpenRestorePoint(
  pg: PgService,
): Promise<RestorePoint | undefined> {
  const { rows } = await pg.query<RestorePointRow>(
    `${SELECT_POINTS} WHERE p.status = 'open' LIMIT 1`,
  );
  return rows[0] ? rowToRestorePoint(rows[0]) : undefined;
}

export async function listRestorePoints(
  pg: PgService,
  limit = 20,
): Promise<RestorePoint[]> {
  const { rows } = await pg.query<RestorePointRow>(
    `${SELECT_POINTS} ORDER BY p.opened_at DESC LIMIT $1`,
    [limit],
  );
  return rows.map(rowToRestorePoint);
}

/**
 * Reverts every change recorded since the window opened.
 *
 * Wrapped in an explicit transaction because the SQL function relies on
 * `SET LOCAL session_replication_role`: outside a transaction block that is a
 * no-op with only a warning, and the restore would run with foreign keys live.
 *
 * Detaching the triggers is a separate statement *after* the commit, not part
 * of it. `DROP TRIGGER` takes an ACCESS EXCLUSIVE lock on each tracked table,
 * so inside the transaction a concurrent writer — a rider handset posting GPS,
 * the clock's own write-through landing a moment late — deadlocks the rollback
 * and takes the whole replay down with it.
 */
export async function rollbackRestorePoint(
  pg: PgService,
  id: string,
  actor: string,
): Promise<RollbackResult> {
  const result = await pg.withTransaction(async () => {
    const { rows } = await pg.query<{ result: RollbackResult }>(
      'SELECT renier_sim_rollback_restore_point($1, $2) AS result',
      [id, actor],
    );
    const value = rows[0]?.result;
    if (!value) {
      throw new Error('The rollback returned no result.');
    }
    return {
      reverted: Number(value.reverted ?? 0),
      counts: value.counts ?? {},
      foreignKeysSuspended: value.foreignKeysSuspended !== false,
    };
  });

  await detachJournalTriggersQuietly(pg);
  return result;
}

/** Closes the window and keeps everything done inside it. */
export async function releaseRestorePoint(
  pg: PgService,
  id: string,
  actor: string,
): Promise<{ discarded: number }> {
  const discarded = await pg.withTransaction(async () => {
    const { rows } = await pg.query<{ discarded: string }>(
      'SELECT renier_sim_release_restore_point($1, $2) AS discarded',
      [id, actor],
    );
    return toNumber(rows[0]?.discarded ?? 0) ?? 0;
  });

  await detachJournalTriggersQuietly(pg);
  return { discarded };
}

/**
 * Best-effort trigger detach, bounded so it cannot block on a busy table.
 *
 * Safe to fail. A trigger left attached with no open window records nothing —
 * it reads the open restore point per row and returns immediately when there
 * is none — and the next `renier_sim_attach_triggers()` detaches first, as
 * does the boot guard. The only cost of losing this is one wasted index probe
 * per row change until then, which is not worth risking a lock wait on the
 * operator's rollback.
 */
async function detachJournalTriggersQuietly(pg: PgService): Promise<void> {
  try {
    await pg.withTransaction(async () => {
      await pg.query(`SET LOCAL lock_timeout = '3s'`);
      await pg.query('SELECT renier_sim_detach_triggers()');
    });
  } catch {
    // Reported by the caller if it matters; see the note above.
  }
}

/**
 * Removes the journal triggers from every tracked table.
 *
 * Used by the boot-time guard: the triggers are schema state, so they outlive
 * the process that attached them. An environment that comes up with
 * SIMULATION_ENABLED off must not keep journalling.
 */
export async function detachJournalTriggers(pg: PgService): Promise<number> {
  const { rows } = await pg.query<{ dropped: number }>(
    'SELECT renier_sim_detach_triggers() AS dropped',
  );
  return toNumber(rows[0]?.dropped ?? 0) ?? 0;
}

/** True once `0011_simulation_restore_points.sql` has been applied. */
export async function restorePointsAvailable(pg: PgService): Promise<boolean> {
  const { rows } = await pg.query<{ present: boolean }>(
    `SELECT to_regprocedure('renier_sim_detach_triggers()') IS NOT NULL
              AND to_regclass('simulation_restore_points') IS NOT NULL
            AS present`,
  );
  return rows[0]?.present === true;
}
