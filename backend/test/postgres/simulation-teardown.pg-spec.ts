import { randomUUID } from 'crypto';
import { PgService } from '../../src/postgres/pg.service';
import { teardownSeededRun } from '../../src/modules/simulation/teardown';
import { closePg, createPgService, truncateAll } from './harness';

/**
 * Teardown has to survive a tester using the seeded data.
 *
 * The run tag arrives on the `X-Test-Run-Id` header and nothing but the seeder
 * sends it, so anything done through the app lands untagged. Because
 * `proof_of_delivery.order_id` and `orders.sender_id` are `NO ACTION` rather
 * than `CASCADE`, a tag-only delete does not merely leave those rows behind —
 * it aborts on a foreign key violation, leaving no way to revert at all.
 *
 * These tests build a seeded run, take two actions against it the way a tester
 * would, and assert teardown still completes and still leaves real data alone.
 */
describe('simulation teardown (postgres)', () => {
  const TAG = 'sim-teardown-spec';
  let pg: PgService;

  beforeAll(() => {
    pg = createPgService();
  });

  afterAll(async () => {
    await closePg(pg);
  });

  beforeEach(async () => {
    await truncateAll(pg);
  });

  async function insertProfile(
    role: 'member' | 'rider',
    testRunId: string | null,
  ): Promise<string> {
    const { rows } = await pg.query<{ id: string }>(
      `INSERT INTO profiles
         (auth_id, test_run_id, role, full_name, contact_number, email,
          registration_status, is_active)
       VALUES ($1,$2,$3,'Spec Person','09170000000',$4,'approved',true)
       RETURNING id`,
      [randomUUID(), testRunId, role, `${randomUUID()}@spec.test`],
    );
    return rows[0].id;
  }

  async function insertRider(profileId: string): Promise<string> {
    const { rows } = await pg.query<{ id: string }>(
      `INSERT INTO rider_profiles (profile_id, coverage_zone, is_available)
       VALUES ($1, '["Makati"]'::jsonb, true) RETURNING id`,
      [profileId],
    );
    return rows[0].id;
  }

  async function insertOrder(
    senderId: string,
    testRunId: string | null,
  ): Promise<string> {
    const { rows } = await pg.query<{ id: string }>(
      `INSERT INTO orders
         (test_run_id, reference_code, sender_id, recipient_name,
          recipient_contact, pickup_address, pickup_latitude, pickup_longitude,
          dropoff_address, dropoff_latitude, dropoff_longitude,
          preferred_pickup_date, preferred_delivery_date, item_description)
       VALUES ($1,$2,$3,'R','09170000001','A',14.55,121.02,'B',14.60,121.03,
               CURRENT_DATE, CURRENT_DATE,'item')
       RETURNING id`,
      [testRunId, `RE-${randomUUID().slice(0, 12)}`, senderId],
    );
    return rows[0].id;
  }

  async function insertStop(
    orderId: string,
    testRunId: string | null,
  ): Promise<string> {
    const { rows } = await pg.query<{ id: string }>(
      `INSERT INTO stops
         (test_run_id, order_id, type, scheduled_date, address, latitude,
          longitude, contact_name, contact_number)
       VALUES ($1,$2,'delivery',CURRENT_DATE,'A',14.55,121.02,'C','09170000002')
       RETURNING id`,
      [testRunId, orderId],
    );
    return rows[0].id;
  }

  /** A proof of delivery, as captured through the app: no run tag. */
  async function insertUntaggedPod(
    orderId: string,
    stopId: string,
    riderId: string,
  ): Promise<void> {
    await pg.query(
      `INSERT INTO proof_of_delivery
         (test_run_id, order_id, stop_id, rider_id, photo_path, signature_path,
          payment_status, captured_at)
       VALUES (NULL,$1,$2,$3,'p.jpg','s.png','paid', now())`,
      [orderId, stopId, riderId],
    );
  }

  async function count(table: string): Promise<number> {
    const { rows } = await pg.query<{ n: string }>(
      `SELECT count(*)::int AS n FROM ${table}`,
    );
    return Number(rows[0].n);
  }

  it('refuses a tag too short to be a real one', async () => {
    await expect(teardownSeededRun(pg, 'sim')).rejects.toThrow(
      /at least 8 characters/,
    );
    await expect(teardownSeededRun(pg, '   ')).rejects.toThrow(
      /at least 8 characters/,
    );
  });

  it('removes a seeded run even when a tester captured proof of delivery on it', async () => {
    const riderProfile = await insertProfile('rider', TAG);
    const rider = await insertRider(riderProfile);
    const member = await insertProfile('member', TAG);
    const order = await insertOrder(member, TAG);
    const stop = await insertStop(order, TAG);

    // The action that used to abort the whole teardown.
    await insertUntaggedPod(order, stop, rider);

    const counts = await teardownSeededRun(pg, TAG);

    expect(counts['proof_of_delivery']).toBe(1);
    expect(await count('proof_of_delivery')).toBe(0);
    expect(await count('stops')).toBe(0);
    expect(await count('orders')).toBe(0);
    expect(await count('profiles')).toBe(0);
  });

  it('removes an untagged booking made by a seeded member', async () => {
    const member = await insertProfile('member', TAG);
    // A booking placed through the app: no header, so no tag, but the sender
    // is a seeded account.
    const order = await insertOrder(member, null);
    await insertStop(order, null);

    await teardownSeededRun(pg, TAG);

    expect(await count('orders')).toBe(0);
    expect(await count('stops')).toBe(0);
    expect(await count('profiles')).toBe(0);
  });

  it('leaves real data alone', async () => {
    const realMember = await insertProfile('member', null);
    const realOrder = await insertOrder(realMember, null);
    await insertStop(realOrder, null);

    const seededMember = await insertProfile('member', TAG);
    await insertOrder(seededMember, TAG);

    await teardownSeededRun(pg, TAG);

    expect(await count('orders')).toBe(1);
    expect(await count('profiles')).toBe(1);
    expect(await count('stops')).toBe(1);
    const { rows } = await pg.query<{ id: string }>('SELECT id FROM profiles');
    expect(rows[0].id).toBe(realMember);
  });

  it('detaches a real order that names a seeded profile rather than deleting it', async () => {
    const realMember = await insertProfile('member', null);
    const seeded = await insertProfile('member', TAG);
    const realOrder = await insertOrder(realMember, null);
    // A real booking addressed to a seeded recipient.
    await pg.query('UPDATE orders SET recipient_id = $1 WHERE id = $2', [
      seeded,
      realOrder,
    ]);

    await teardownSeededRun(pg, TAG);

    const { rows } = await pg.query<{
      id: string;
      recipient_id: string | null;
    }>('SELECT id, recipient_id FROM orders');
    expect(rows).toHaveLength(1);
    expect(rows[0].id).toBe(realOrder);
    expect(rows[0].recipient_id).toBeNull();
  });

  it('detaches a real stop from a batch assigned to a seeded rider', async () => {
    const riderProfile = await insertProfile('rider', TAG);
    const rider = await insertRider(riderProfile);
    const realMember = await insertProfile('member', null);
    const realOrder = await insertOrder(realMember, null);
    const realStop = await insertStop(realOrder, null);

    // Batch generated by hand: untagged, but assigned to a seeded rider and
    // holding a real stop.
    const { rows: batchRows } = await pg.query<{ id: string }>(
      `INSERT INTO batches (batch_date, assigned_hub, assigned_rider_id)
       VALUES (CURRENT_DATE, 'makati', $1) RETURNING id`,
      [rider],
    );
    await pg.query('UPDATE stops SET batch_id = $1 WHERE id = $2', [
      batchRows[0].id,
      realStop,
    ]);

    await teardownSeededRun(pg, TAG);

    expect(await count('batches')).toBe(0);
    const { rows } = await pg.query<{ batch_id: string | null }>(
      'SELECT batch_id FROM stops',
    );
    expect(rows).toHaveLength(1);
    expect(rows[0].batch_id).toBeNull();
  });
});
