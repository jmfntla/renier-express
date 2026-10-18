import { randomUUID } from 'crypto';
import { PgService } from '../../src/postgres/pg.service';
import {
  detachJournalTriggers,
  getOpenRestorePoint,
  listRestorePoints,
  openRestorePoint,
  releaseRestorePoint,
  rollbackRestorePoint,
} from '../../src/modules/simulation/restore-point';
import { closePg, createPgService, truncateAll } from './harness';

/**
 * Restore points answer the question tag teardown cannot: put the database
 * back the way it was, including changes to rows that carry no run tag and
 * never will.
 *
 * Every assertion here is about a row that existed *before* the window opened.
 * That is the whole point — deleting what the seeder wrote is the easy half,
 * and the half that was already covered.
 */
describe('simulation restore points (postgres)', () => {
  let pg: PgService;

  beforeAll(() => {
    pg = createPgService();
  });

  afterAll(async () => {
    await closePg(pg);
  });

  beforeEach(async () => {
    // Triggers live in the schema, not in a row, so TRUNCATE does not remove
    // them. A spec that failed with a window open would otherwise leave the
    // next one journalling into a restore point that no longer exists.
    await detachJournalTriggers(pg);
    await truncateAll(pg);
  });

  afterEach(async () => {
    await detachJournalTriggers(pg);
  });

  async function insertProfile(
    overrides: {
      role?: 'admin' | 'member' | 'rider';
      registrationStatus?: 'pending' | 'approved' | 'rejected';
      testRunId?: string | null;
    } = {},
  ): Promise<string> {
    const { rows } = await pg.query<{ id: string }>(
      `INSERT INTO profiles
         (auth_id, test_run_id, role, full_name, contact_number, email,
          registration_status, is_active)
       VALUES ($1,$2,$3,'Spec Person','09170000000',$4,$5,true)
       RETURNING id`,
      [
        randomUUID(),
        overrides.testRunId ?? null,
        overrides.role ?? 'member',
        `${randomUUID()}@spec.test`,
        overrides.registrationStatus ?? 'approved',
      ],
    );
    return rows[0].id;
  }

  async function insertOrder(senderId: string): Promise<string> {
    const { rows } = await pg.query<{ id: string }>(
      `INSERT INTO orders
         (reference_code, sender_id, recipient_name, recipient_contact,
          pickup_address, pickup_latitude, pickup_longitude,
          dropoff_address, dropoff_latitude, dropoff_longitude,
          preferred_pickup_date, preferred_delivery_date, item_description,
          current_status, delivery_fee_amount)
       VALUES ($1,$2,'R','09170000001','A',14.55,121.02,'B',14.60,121.03,
               CURRENT_DATE, CURRENT_DATE, 'item', 'confirmed', 100)
       RETURNING id`,
      [`RE-RP-${randomUUID().slice(0, 8).toUpperCase()}`, senderId],
    );
    return rows[0].id;
  }

  async function orderStatus(id: string): Promise<string | undefined> {
    const { rows } = await pg.query<{ current_status: string }>(
      'SELECT current_status FROM orders WHERE id = $1',
      [id],
    );
    return rows[0]?.current_status;
  }

  async function countOrders(): Promise<number> {
    const { rows } = await pg.query<{ total: string }>(
      'SELECT count(*)::text AS total FROM orders',
    );
    return Number(rows[0].total);
  }

  it('reverts inserts, updates and deletes made while it was open', async () => {
    const member = await insertProfile();
    const untouchedOrder = await insertOrder(member);
    const editedOrder = await insertOrder(member);
    const doomedOrder = await insertOrder(member);

    const point = await openRestorePoint(pg, 'spec window', 'spec', 0);
    expect(point.status).toBe('open');

    const seededOrder = await insertOrder(member);
    await pg.query(
      `UPDATE orders SET current_status = 'cancelled',
                         cancellation_reason = 'simulated'
        WHERE id = $1`,
      [editedOrder],
    );
    await pg.query('DELETE FROM orders WHERE id = $1', [doomedOrder]);

    // 3 pre-existing + 1 seeded - 1 deleted. The count alone is the same
    // before and after the rollback, so the assertions below name the rows.
    expect(await countOrders()).toBe(3);
    expect(await orderStatus(seededOrder)).toBe('confirmed');
    expect(await orderStatus(doomedOrder)).toBeUndefined();
    expect(await orderStatus(editedOrder)).toBe('cancelled');

    const result = await rollbackRestorePoint(pg, point.id, 'spec');

    expect(result.reverted).toBeGreaterThanOrEqual(3);
    expect(result.counts.orders).toBeGreaterThanOrEqual(3);
    // Back to the three it started with: the insert is gone, the delete is
    // back, and the untouched row was never involved.
    expect(await countOrders()).toBe(3);
    expect(await orderStatus(seededOrder)).toBeUndefined();
    expect(await orderStatus(doomedOrder)).toBe('confirmed');
    expect(await orderStatus(untouchedOrder)).toBe('confirmed');
    // Column-level restore, not just row-level: the reason set during the
    // window is gone too.
    expect(await orderStatus(editedOrder)).toBe('confirmed');
    const { rows } = await pg.query<{ cancellation_reason: string | null }>(
      'SELECT cancellation_reason FROM orders WHERE id = $1',
      [editedOrder],
    );
    expect(rows[0].cancellation_reason).toBeNull();
  });

  it('reverts an untagged change to a pre-existing row — the case teardown cannot', async () => {
    const member = await insertProfile({ registrationStatus: 'approved' });

    const point = await openRestorePoint(pg, 'suspension spec', 'spec', 0);
    // Exactly what an admin suspending a member through the app writes: no run
    // tag anywhere, so no tag-scoped delete could ever find or undo it.
    await pg.query(
      `UPDATE profiles
          SET registration_status = 'rejected',
              rejection_reason = 'suspended during the test',
              is_active = false
        WHERE id = $1`,
      [member],
    );

    await rollbackRestorePoint(pg, point.id, 'spec');

    const { rows } = await pg.query<{
      registration_status: string;
      rejection_reason: string | null;
      is_active: boolean;
    }>(
      `SELECT registration_status, rejection_reason, is_active
         FROM profiles WHERE id = $1`,
      [member],
    );
    expect(rows[0]).toMatchObject({
      registration_status: 'approved',
      rejection_reason: null,
      is_active: true,
    });
  });

  it('restores a parent whose children were deleted first', async () => {
    const member = await insertProfile();
    const order = await insertOrder(member);
    await pg.query(
      `INSERT INTO stops
         (order_id, type, scheduled_date, address, latitude, longitude,
          contact_name, contact_number)
       VALUES ($1, 'pickup', CURRENT_DATE, 'A', 14.55, 121.02, 'S', '09170000001'),
              ($1, 'delivery', CURRENT_DATE, 'B', 14.60, 121.03, 'R', '09170000002')`,
      [order],
    );

    const point = await openRestorePoint(pg, 'cascade spec', 'spec', 0);
    // Children before parent, which is the only order the foreign keys allow
    // going forward — so the undo has to re-create them parent before child.
    await pg.query('DELETE FROM stops WHERE order_id = $1', [order]);
    await pg.query('DELETE FROM orders WHERE id = $1', [order]);

    const result = await rollbackRestorePoint(pg, point.id, 'spec');
    expect(result.foreignKeysSuspended).toBe(true);

    expect(await orderStatus(order)).toBe('confirmed');
    const { rows } = await pg.query<{ total: string }>(
      'SELECT count(*)::text AS total FROM stops WHERE order_id = $1',
      [order],
    );
    expect(Number(rows[0].total)).toBe(2);
  });

  it('tracks a live journal count and detaches its triggers when it closes', async () => {
    const member = await insertProfile();
    const point = await openRestorePoint(pg, 'count spec', 'spec', 0);

    const attached = await pg.query<{ total: string }>(
      `SELECT count(*)::text AS total FROM pg_trigger
        WHERE tgname = 'zz_renier_sim_journal'`,
    );
    expect(Number(attached.rows[0].total)).toBeGreaterThan(10);

    await insertOrder(member);
    await insertOrder(member);

    const open = await getOpenRestorePoint(pg);
    expect(open?.id).toBe(point.id);
    expect(open?.journaledRows).toBeGreaterThanOrEqual(2);

    await rollbackRestorePoint(pg, point.id, 'spec');

    const after = await pg.query<{ total: string }>(
      `SELECT count(*)::text AS total FROM pg_trigger
        WHERE tgname = 'zz_renier_sim_journal'`,
    );
    expect(Number(after.rows[0].total)).toBe(0);
    expect(await getOpenRestorePoint(pg)).toBeUndefined();
    const [closed] = await listRestorePoints(pg);
    expect(closed).toMatchObject({ status: 'rolled_back' });
    expect(closed.revertedRows).toBeGreaterThanOrEqual(2);
  });

  it('releasing keeps the changes and stops recording', async () => {
    const member = await insertProfile();
    const point = await openRestorePoint(pg, 'release spec', 'spec', 0);
    await insertOrder(member);

    const { discarded } = await releaseRestorePoint(pg, point.id, 'spec');
    expect(discarded).toBeGreaterThanOrEqual(1);
    expect(await countOrders()).toBe(1);
    expect(await getOpenRestorePoint(pg)).toBeUndefined();

    // Nothing is recorded after release, so there is nothing left to undo.
    await insertOrder(member);
    const { rows } = await pg.query<{ total: string }>(
      'SELECT count(*)::text AS total FROM simulation_journal',
    );
    expect(Number(rows[0].total)).toBe(0);
    expect(await countOrders()).toBe(2);
  });

  it('refuses a second open window, and refuses to close one twice', async () => {
    const point = await openRestorePoint(pg, 'first', 'spec', 0);

    await expect(openRestorePoint(pg, 'second', 'spec', 0)).rejects.toThrow(
      /already open/i,
    );

    await rollbackRestorePoint(pg, point.id, 'spec');
    await expect(rollbackRestorePoint(pg, point.id, 'spec')).rejects.toThrow(
      /not open/i,
    );
    await expect(releaseRestorePoint(pg, point.id, 'spec')).rejects.toThrow(
      /not open/i,
    );
  });

  it('records the clock offset the window opened at', async () => {
    const point = await openRestorePoint(pg, 'clock spec', 'spec', 259_200_000);
    expect(point.clockOffsetMs).toBe(259_200_000);
    await releaseRestorePoint(pg, point.id, 'spec');
  });

  it('records nothing at all while no window is open', async () => {
    const member = await insertProfile();
    await insertOrder(member);
    const { rows } = await pg.query<{ total: string }>(
      'SELECT count(*)::text AS total FROM simulation_journal',
    );
    expect(Number(rows[0].total)).toBe(0);
  });
});
