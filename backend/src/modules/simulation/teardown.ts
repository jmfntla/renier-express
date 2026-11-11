import { PgService } from '../../postgres/pg.service';

/**
 * Removes a seeded run and everything reachable from it.
 *
 * Deleting only rows carrying the run tag is not enough. The tag arrives on the
 * `X-Test-Run-Id` header and nothing but the seeder sends it — not the mobile
 * app, not Swagger, not the admin screens. So every action a tester takes
 * against seeded data by hand lands *untagged*.
 *
 * That is not merely untidy. `proof_of_delivery.order_id`,
 * `proof_of_pickup.order_id` and `orders.sender_id` are `NO ACTION`, not
 * `CASCADE`, so a single untagged proof of delivery captured through the app
 * aborts the entire teardown on a foreign key violation and leaves the operator
 * with no way to revert.
 *
 * This therefore deletes what is *reachable from* the seeded data rather than
 * what is labelled with it: rows belonging to seeded orders, stops, batches and
 * riders go too, however they were created.
 *
 * `_sim_profiles` is the one set that is never widened. Every other set derives
 * from it, so widening it is exactly how a scoped delete would reach a real
 * user's account.
 */

/** Minimum tag length. An empty or stubby tag is how this becomes a table wipe. */
export const MIN_TAG_LENGTH = 8;

interface Step {
  label: string;
  sql: string;
}

/**
 * Rows that belong to the seeded world, children first.
 *
 * Statements referencing `$1` are bound to the tag; the rest work purely off
 * the resolved id sets. Postgres rejects a bind supplying parameters the
 * statement does not reference, so the binding is decided per statement.
 */
const STEPS: Step[] = [
  // --- leaf rows ------------------------------------------------------------
  {
    label: 'ratings',
    sql: `DELETE FROM ratings WHERE test_run_id = $1
            OR order_id IN (SELECT id FROM _sim_orders)
            OR rider_id IN (SELECT id FROM _sim_riders)
            OR by_profile_id IN (SELECT id FROM _sim_profiles)`,
  },
  {
    label: 'proof_of_delivery',
    sql: `DELETE FROM proof_of_delivery WHERE test_run_id = $1
            OR order_id IN (SELECT id FROM _sim_orders)
            OR stop_id IN (SELECT id FROM _sim_stops)
            OR rider_id IN (SELECT id FROM _sim_riders)`,
  },
  {
    label: 'proof_of_pickup',
    sql: `DELETE FROM proof_of_pickup WHERE test_run_id = $1
            OR order_id IN (SELECT id FROM _sim_orders)
            OR stop_id IN (SELECT id FROM _sim_stops)
            OR rider_id IN (SELECT id FROM _sim_riders)`,
  },
  {
    label: 'remittances',
    sql: `DELETE FROM remittances WHERE test_run_id = $1
            OR rider_id IN (SELECT id FROM _sim_riders)
            OR recorded_by IN (SELECT id FROM _sim_profiles)`,
  },
  {
    label: 'rider_locations',
    sql: `DELETE FROM rider_locations WHERE test_run_id = $1
            OR rider_id IN (SELECT id FROM _sim_riders)`,
  },
  {
    // order_id here is free text rather than a foreign key, so this is
    // tidiness rather than a constraint requirement.
    label: 'ai_training_data',
    sql: `DELETE FROM ai_training_data WHERE test_run_id = $1
            OR order_id IN (SELECT id::text FROM _sim_orders)`,
  },
  {
    // order_id is NO ACTION, so archived seeded orders would otherwise block
    // the orders delete below. Archives carry no tag of their own.
    label: 'encrypted_archives',
    sql: `DELETE FROM encrypted_archives
           WHERE order_id IN (SELECT id FROM _sim_orders)`,
  },
  {
    // A seeded admin unlocking a real order leaves a row that would block
    // deleting that admin, the same as order_status_history.changed_by.
    label: 'archive_unlocks',
    sql: `DELETE FROM archive_unlocks
           WHERE order_id IN (SELECT id FROM _sim_orders)
              OR admin_id IN (SELECT id FROM _sim_profiles)`,
  },
  {
    label: 'notifications',
    sql: `DELETE FROM notifications WHERE test_run_id = $1
            OR recipient_id IN (SELECT id FROM _sim_profiles)`,
  },
  {
    label: 'device_tokens',
    sql: `DELETE FROM device_tokens WHERE test_run_id = $1
            OR profile_id IN (SELECT id FROM _sim_profiles)`,
  },
  {
    // `changed_by` matters on its own: a seeded rider moving a real order
    // leaves a history row that would otherwise block deleting that rider.
    label: 'order_status_history',
    sql: `DELETE FROM order_status_history WHERE test_run_id = $1
            OR order_id IN (SELECT id FROM _sim_orders)
            OR changed_by IN (SELECT id FROM _sim_profiles)`,
  },

  // --- detach survivors -----------------------------------------------------
  // Real rows that point into the seeded world. Nulling the reference keeps the
  // real row instead of deleting it or letting it block the delete.
  {
    label: 'stops.batch_id detached',
    sql: `UPDATE stops SET batch_id = NULL
           WHERE batch_id IN (SELECT id FROM _sim_batches)
             AND id NOT IN (SELECT id FROM _sim_stops)`,
  },
  {
    label: 'stops.completed_by_rider_id detached',
    sql: `UPDATE stops SET completed_by_rider_id = NULL
           WHERE completed_by_rider_id IN (SELECT id FROM _sim_riders)
             AND id NOT IN (SELECT id FROM _sim_stops)`,
  },
  {
    label: 'orders.recipient_id detached',
    sql: `UPDATE orders SET recipient_id = NULL
           WHERE recipient_id IN (SELECT id FROM _sim_profiles)
             AND id NOT IN (SELECT id FROM _sim_orders)`,
  },
  {
    label: 'orders.cancelled_by detached',
    sql: `UPDATE orders SET cancelled_by = NULL
           WHERE cancelled_by IN (SELECT id FROM _sim_profiles)
             AND id NOT IN (SELECT id FROM _sim_orders)`,
  },
  {
    label: 'invite_links detached',
    sql: `UPDATE invite_links SET created_by = NULL, used_by = NULL
           WHERE created_by IN (SELECT id FROM _sim_profiles)
              OR used_by IN (SELECT id FROM _sim_profiles)`,
  },
  {
    label: 'system_config detached',
    sql: `UPDATE system_config SET updated_by = NULL
           WHERE updated_by IN (SELECT id FROM _sim_profiles)`,
  },

  // --- the seeded world itself, children before parents ---------------------
  {
    label: 'stops',
    sql: `DELETE FROM stops WHERE id IN (SELECT id FROM _sim_stops)`,
  },
  {
    label: 'batches',
    sql: `DELETE FROM batches WHERE id IN (SELECT id FROM _sim_batches)`,
  },
  {
    label: 'orders',
    sql: `DELETE FROM orders WHERE id IN (SELECT id FROM _sim_orders)`,
  },
  {
    // Strictly tag-scoped, always. addresses, rider_profiles, device_tokens,
    // notification_preferences and auth_codes cascade from here.
    label: 'profiles',
    sql: `DELETE FROM profiles WHERE test_run_id = $1`,
  },
];

/**
 * Validates a run tag and returns it trimmed.
 *
 * Exported so callers can reject a dangerous tag before doing anything else —
 * that check must not sit behind an environment check, or a bad tag reads back
 * as a configuration problem.
 */
export function assertTeardownTag(tag: string): string {
  const trimmed = (tag ?? '').trim();
  if (trimmed.length < MIN_TAG_LENGTH) {
    throw new Error(
      `Refusing to tear down with tag "${trimmed}": a run tag must be at ` +
        `least ${MIN_TAG_LENGTH} characters. An empty or short tag is how a ` +
        'scoped delete turns into a table wipe.',
    );
  }
  return trimmed;
}

export async function teardownSeededRun(
  pg: PgService,
  tag: string,
): Promise<Record<string, number>> {
  const trimmed = assertTeardownTag(tag);

  const counts: Record<string, number> = {};

  await pg.withTransaction(async () => {
    // Materialised up front: each DELETE would otherwise change what the next
    // statement's subquery matches.
    await pg.query(
      `CREATE TEMP TABLE _sim_profiles ON COMMIT DROP AS
         SELECT id FROM profiles WHERE test_run_id = $1`,
      [trimmed],
    );
    await pg.query(
      `CREATE TEMP TABLE _sim_riders ON COMMIT DROP AS
         SELECT id FROM rider_profiles
          WHERE profile_id IN (SELECT id FROM _sim_profiles)`,
    );
    await pg.query(
      `CREATE TEMP TABLE _sim_orders ON COMMIT DROP AS
         SELECT id FROM orders
          WHERE test_run_id = $1
             OR sender_id IN (SELECT id FROM _sim_profiles)`,
      [trimmed],
    );
    await pg.query(
      `CREATE TEMP TABLE _sim_stops ON COMMIT DROP AS
         SELECT id FROM stops
          WHERE test_run_id = $1
             OR order_id IN (SELECT id FROM _sim_orders)`,
      [trimmed],
    );
    await pg.query(
      `CREATE TEMP TABLE _sim_batches ON COMMIT DROP AS
         SELECT id FROM batches
          WHERE test_run_id = $1
             OR assigned_rider_id IN (SELECT id FROM _sim_riders)`,
      [trimmed],
    );

    for (const step of STEPS) {
      const result = await pg.query(
        step.sql,
        step.sql.includes('$1') ? [trimmed] : [],
      );
      if (result.rowCount) {
        counts[step.label] = result.rowCount;
      }
    }
  });

  return counts;
}
