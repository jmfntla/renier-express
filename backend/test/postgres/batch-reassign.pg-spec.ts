import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from '../../src/app.module';
import { PgService } from '../../src/postgres/pg.service';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { PostgresStopRepository } from '../../src/repositories/stop.repository.postgres';
import { PostgresBatchRepository } from '../../src/repositories/batch.repository.postgres';
import { PostgresRiderProfileRepository } from '../../src/repositories/rider-profile.repository.postgres';
import { Batch, Order, Stop } from '../../src/store/types';
import { memberInput, orderInput, truncateAll } from './harness';

/**
 * Removing a booking from one draft batch and adding it to another, end to end
 * over HTTP against real Postgres. The admin app does exactly this: "Remove"
 * on batch A's detail screen (PATCH /admin/stops/:id/move with
 * targetBatchId: null), then "Add orders" on batch B, which lists
 * GET /admin/batches/:id/eligible-stops and moves the picked stop in.
 */
describe('Reassigning a booking between draft batches over Postgres', () => {
  let app: INestApplication<App>;
  let pg: PgService;
  let adminToken: string;
  const previousSecret = process.env.JWT_SECRET;
  const previousPush = process.env.PUSH_TRANSPORT;
  const date = '2026-12-01';

  beforeAll(async () => {
    process.env.JWT_SECRET = 'batch-reassign-pg-test-secret';
    process.env.PUSH_TRANSPORT = 'log';
    const module = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = module.createNestApplication();
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        transform: true,
        forbidNonWhitelisted: true,
      }),
    );
    await app.init();
    pg = module.get(PgService);
  });

  beforeEach(async () => {
    await truncateAll(pg);
    await new PostgresProfileRepository(pg).create(
      memberInput({
        role: 'admin',
        email: 'admin@example.test',
        passwordHash: await bcrypt.hash('Admin123!', 10),
      }),
    );
    const login = await request(app.getHttpServer())
      .post('/auth/login')
      .send({ email: 'admin@example.test', password: 'Admin123!' })
      .expect(201);
    adminToken = (login.body as { accessToken: string }).accessToken;
  });

  afterAll(async () => {
    await app.close();
    if (previousSecret === undefined) delete process.env.JWT_SECRET;
    else process.env.JWT_SECRET = previousSecret;
    if (previousPush === undefined) delete process.env.PUSH_TRANSPORT;
    else process.env.PUSH_TRANSPORT = previousPush;
  });

  const http = () => request(app.getHttpServer());
  const auth = () => ({ Authorization: `Bearer ${adminToken}` });

  async function seed(options: { sameDay: boolean }) {
    const orders = new PostgresOrderRepository(pg);
    const stops = new PostgresStopRepository(pg);
    const batches = new PostgresBatchRepository(pg);
    const member = await new PostgresProfileRepository(pg).create(
      memberInput(),
    );
    const order: Order = await orders.create(
      orderInput(member.id, {
        preferredPickupDate: date,
        preferredDeliveryDate: options.sameDay ? date : '2026-12-02',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
      }),
    );
    const batchInput = (clusterLabel: number) => ({
      batchDate: date,
      assignedHub: 'makati' as const,
      clusterLabel,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: true,
      stopCount: 0,
      totalDistanceKm: 12.5,
      estimatedDurationHours: 1.5,
    });
    const batchA: Batch = await batches.create(batchInput(0));
    const batchB: Batch = await batches.create(batchInput(1));
    const stopBase = {
      scheduledDate: date,
      contactName: 'Contact',
      contactNumber: '09170000003',
      assignedHub: 'makati' as const,
      isCompleted: false,
      isPriority: false,
    };
    const pickup: Stop = await stops.create({
      ...stopBase,
      orderId: order.id,
      type: 'pickup',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      batchId: batchA.id,
      routeSequenceIndex: 0,
    });
    const delivery: Stop | undefined = options.sameDay
      ? await stops.create({
          ...stopBase,
          orderId: order.id,
          type: 'delivery',
          address: order.dropoffAddress,
          latitude: order.dropoffLatitude,
          longitude: order.dropoffLongitude,
          batchId: batchA.id,
          routeSequenceIndex: 1,
        })
      : undefined;
    await batches.update(batchA.id, { stopCount: options.sameDay ? 2 : 1 });
    return { order, batchA, batchB, pickup, delivery };
  }

  /** Every row that describes where this booking sits. */
  async function dumpRows(orderId: string, batchIds: string[]) {
    const [order, stops, batches] = await Promise.all([
      pg.query(
        `SELECT id, reference_code, current_status, preferred_pickup_date::text,
                preferred_delivery_date::text, assigned_hub
           FROM orders WHERE id = $1`,
        [orderId],
      ),
      pg.query(
        `SELECT id, type, scheduled_date::text, assigned_hub, batch_id,
                route_sequence_index, is_completed
           FROM stops WHERE order_id = $1 ORDER BY type::text`,
        [orderId],
      ),
      pg.query(
        `SELECT id, cluster_label, batch_date::text, assigned_hub,
                assigned_rider_id, is_confirmed, is_route_optimized,
                stop_count, total_distance_km, estimated_duration_hours
           FROM batches WHERE id = ANY($1::uuid[]) ORDER BY cluster_label`,
        [batchIds],
      ),
    ]);
    return { order: order.rows, stops: stops.rows, batches: batches.rows };
  }

  async function removeThenAdd(sameDay: boolean) {
    const { order, batchA, batchB, pickup } = await seed({ sameDay });

    await http()
      .patch(`/admin/stops/${pickup.id}/move`)
      .set(auth())
      .send({ targetBatchId: null })
      .expect(200);

    const afterRemoval = await dumpRows(order.id, [batchA.id, batchB.id]);
    if (process.env.DUMP_REASSIGN_ROWS === '1') {
      console.log(
        `after removal (sameDay=${sameDay}):\n` +
          JSON.stringify(afterRemoval, null, 2),
      );
    }

    const eligible = await http()
      .get(`/admin/batches/${batchB.id}/eligible-stops`)
      .set(auth())
      .expect(200);
    const offered = (eligible.body as Array<{ id: string }>).map((s) => s.id);
    expect(offered).toContain(pickup.id);

    await http()
      .patch(`/admin/stops/${pickup.id}/move`)
      .set(auth())
      .send({ targetBatchId: batchB.id })
      .expect(200);

    return { order, batchA, batchB, pickup, afterRemoval };
  }

  it('moves a next-day booking out of batch A and into batch B', async () => {
    const { order, batchA, batchB, pickup } = await removeThenAdd(false);

    const rows = await dumpRows(order.id, [batchA.id, batchB.id]);
    expect(rows.stops).toEqual([
      expect.objectContaining({ id: pickup.id, batch_id: batchB.id }),
    ]);
    expect(rows.batches).toEqual([
      expect.objectContaining({ id: batchA.id, stop_count: 0 }),
      expect.objectContaining({ id: batchB.id, stop_count: 1 }),
    ]);

    const detailB = await http()
      .get(`/admin/batches/${batchB.id}`)
      .set(auth())
      .expect(200);
    const stopIds = (
      detailB.body as { stops: Array<{ id: string }> }
    ).stops.map((s) => s.id);
    expect(stopIds).toEqual([pickup.id]);
  });

  it('moves a same-day booking (pickup and delivery) from A to B', async () => {
    const { order, batchA, batchB, pickup } = await removeThenAdd(true);

    // The delivery came out of A with its pickup. Putting the pickup in B
    // brings the delivery along: the two have to ride in one batch.
    const final = await dumpRows(order.id, [batchA.id, batchB.id]);
    const delivery = (final.stops as Array<{ id: string; type: string }>).find(
      (s) => s.type === 'delivery',
    )!;
    expect(final.stops).toEqual([
      expect.objectContaining({ id: delivery.id, batch_id: batchB.id }),
      expect.objectContaining({ id: pickup.id, batch_id: batchB.id }),
    ]);
    expect(final.batches).toEqual([
      expect.objectContaining({ id: batchA.id, stop_count: 0 }),
      expect.objectContaining({ id: batchB.id, stop_count: 2 }),
    ]);
  });

  it('moves a same-day delivery removed on its own into another batch, taking its pickup', async () => {
    const { order, batchA, batchB, pickup, delivery } = await seed({
      sameDay: true,
    });

    // The admin removes only the delivery; its pickup stays in batch A.
    await http()
      .patch(`/admin/stops/${delivery!.id}/move`)
      .set(auth())
      .send({ targetBatchId: null })
      .expect(200);

    // Assigning it to B, a batch it was never in, has to work and take the
    // pickup out of A with it.
    await http()
      .patch(`/admin/stops/${delivery!.id}/move`)
      .set(auth())
      .send({ targetBatchId: batchB.id })
      .expect(200);

    const final = await dumpRows(order.id, [batchA.id, batchB.id]);
    expect(final.stops).toEqual([
      expect.objectContaining({ id: delivery!.id, batch_id: batchB.id }),
      expect.objectContaining({ id: pickup.id, batch_id: batchB.id }),
    ]);
    expect(final.batches).toEqual([
      expect.objectContaining({ id: batchA.id, stop_count: 0 }),
      expect.objectContaining({ id: batchB.id, stop_count: 2 }),
    ]);
  });

  it('refuses a same-day delivery whose pickup sits in a confirmed batch', async () => {
    const { order, batchA, batchB, pickup, delivery } = await seed({
      sameDay: true,
    });
    await pg.query(`UPDATE stops SET batch_id = NULL WHERE id = $1`, [
      delivery!.id,
    ]);
    await pg.query(`UPDATE batches SET is_confirmed = true WHERE id = $1`, [
      batchA.id,
    ]);

    const res = await http()
      .patch(`/admin/stops/${delivery!.id}/move`)
      .set(auth())
      .send({ targetBatchId: batchB.id })
      .expect(400);
    expect(res.body.message).toContain('confirmed');

    const final = await dumpRows(order.id, [batchA.id, batchB.id]);
    expect(final.stops).toEqual([
      expect.objectContaining({ id: delivery!.id, batch_id: null }),
      expect.objectContaining({ id: pickup.id, batch_id: batchA.id }),
    ]);
  });

  it('lists a delivery removed on its own as unassigned, with its pickup batch', async () => {
    const { order, batchA, pickup } = await seed({ sameDay: true });
    const rows = await dumpRows(order.id, [batchA.id]);
    const delivery = (rows.stops as Array<{ id: string; type: string }>).find(
      (s) => s.type === 'delivery',
    )!;

    // The admin removes only the delivery. Its pickup stays in batch A.
    await http()
      .patch(`/admin/stops/${delivery.id}/move`)
      .set(auth())
      .send({ targetBatchId: null })
      .expect(200);

    // Reopening the review screen has to find it again, and know the one
    // batch it can go into: the server refuses a same-day delivery anywhere
    // its pickup is not.
    const res = await http()
      .get('/admin/batches/unassigned-stops')
      .query({ date })
      .set(auth())
      .expect(200);
    expect(res.body).toEqual([
      expect.objectContaining({
        id: delivery.id,
        type: 'delivery',
        referenceCode: order.referenceCode,
        preferredPickupDate: date,
        preferredDeliveryDate: date,
        pickupBatchId: batchA.id,
      }),
    ]);
    expect(
      (res.body as Array<{ id: string }>).some((s) => s.id === pickup.id),
    ).toBe(false);
  });

  async function createRider() {
    const profile = await new PostgresProfileRepository(pg).create(
      memberInput({ role: 'rider', fullName: 'Rider One' }),
    );
    return new PostgresRiderProfileRepository(pg).create({
      profileId: profile.id,
      coverageZone: ['Makati'],
      isAvailable: true,
    });
  }

  it('reassigns a stop removed from an auto-generated, rider-assigned draft batch', async () => {
    const orders = new PostgresOrderRepository(pg);
    const stops = new PostgresStopRepository(pg);
    const member = await new PostgresProfileRepository(pg).create(
      memberInput(),
    );
    await createRider();
    await createRider();
    const points = [
      [14.5547, 121.0244],
      [14.5552, 121.025],
      [14.5176, 121.0509],
      [14.518, 121.0515],
    ];
    for (const [lat, lng] of points) {
      const order = await orders.create(
        orderInput(member.id, {
          preferredPickupDate: date,
          preferredDeliveryDate: '2026-12-02',
          pickupLatitude: lat,
          pickupLongitude: lng,
          assignedHub: 'makati',
          currentStatus: 'confirmed',
        }),
      );
      await stops.create({
        orderId: order.id,
        type: 'pickup',
        scheduledDate: date,
        address: order.pickupAddress,
        latitude: lat,
        longitude: lng,
        contactName: 'Contact',
        contactNumber: '09170000003',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    }

    const generated = await http()
      .post('/admin/batches/generate')
      .set(auth())
      .send({ date, maxStopsPerBatch: 2, minStopsPerBatch: 1 })
      .expect(201);
    const created = (generated.body as { batches: Array<{ id: string }> })
      .batches;
    if (process.env.DUMP_REASSIGN_ROWS === '1') {
      console.log('generated:\n' + JSON.stringify(generated.body, null, 2));
    }
    expect(created.length).toBeGreaterThanOrEqual(2);

    const list = await http()
      .get('/admin/batches')
      .query({ date })
      .set(auth())
      .expect(200);
    const drafts = list.body as Array<{
      id: string;
      isConfirmed: boolean;
      assignedRiderId?: string;
    }>;
    const source = drafts[0];
    const target = drafts[1];

    const detail = await http()
      .get(`/admin/batches/${source.id}`)
      .set(auth())
      .expect(200);
    const orphan = (detail.body as { stops: Array<{ id: string }> }).stops[0];

    await http()
      .patch(`/admin/stops/${orphan.id}/move`)
      .set(auth())
      .send({ targetBatchId: null })
      .expect(200);

    const afterRemoval = await http()
      .get('/admin/batches')
      .query({ date })
      .set(auth())
      .expect(200);
    if (process.env.DUMP_REASSIGN_ROWS === '1') {
      console.log(
        'list after removal:\n' + JSON.stringify(afterRemoval.body, null, 2),
      );
    }

    const move = await http()
      .patch(`/admin/stops/${orphan.id}/move`)
      .set(auth())
      .send({ targetBatchId: target.id });
    expect({ status: move.status, body: move.body as unknown }).toMatchObject({
      status: 200,
    });
  });

  it('moves a booking out of a batch that was confirmed and then reopened', async () => {
    const { order, batchA, batchB, pickup } = await seed({ sameDay: false });
    const rider = await createRider();

    await http()
      .patch(`/admin/batches/${batchA.id}`)
      .set(auth())
      .send({ assignedRiderId: rider.id, isConfirmed: true })
      .expect(200);
    await http()
      .post(`/admin/batches/${batchA.id}/unconfirm`)
      .set(auth())
      .expect(201);

    await http()
      .patch(`/admin/stops/${pickup.id}/move`)
      .set(auth())
      .send({ targetBatchId: null })
      .expect(200);

    const afterRemoval = await dumpRows(order.id, [batchA.id, batchB.id]);
    if (process.env.DUMP_REASSIGN_ROWS === '1') {
      console.log(
        'after removal (confirmed then reopened):\n' +
          JSON.stringify(afterRemoval, null, 2),
      );
    }

    const eligible = await http()
      .get(`/admin/batches/${batchB.id}/eligible-stops`)
      .set(auth())
      .expect(200);
    expect((eligible.body as Array<{ id: string }>).map((s) => s.id)).toContain(
      pickup.id,
    );
    await http()
      .patch(`/admin/stops/${pickup.id}/move`)
      .set(auth())
      .send({ targetBatchId: batchB.id })
      .expect(200);

    const rows = await dumpRows(order.id, [batchA.id, batchB.id]);
    expect(rows.stops).toEqual([
      expect.objectContaining({ id: pickup.id, batch_id: batchB.id }),
    ]);
    expect(rows.order[0]).toMatchObject({ current_status: 'confirmed' });
  });
});
