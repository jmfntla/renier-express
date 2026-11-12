import { Test } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from '../../src/app.module';
import { ClockService } from '../../src/common/clock/clock.service';
import { PgService } from '../../src/postgres/pg.service';
import { AppStore } from '../../src/store/app.store';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { PostgresRiderProfileRepository } from '../../src/repositories/rider-profile.repository.postgres';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { PostgresStopRepository } from '../../src/repositories/stop.repository.postgres';
import { PostgresBatchRepository } from '../../src/repositories/batch.repository.postgres';
import { PostgresRiderLocationRepository } from '../../src/repositories/rider-location.repository.postgres';
import { isAssignableRider } from '../../src/common/utils/rider-eligibility';
import { Order } from '../../src/store/types';
import { memberInput, orderInput, truncateAll } from './harness';

/**
 * Rider availability matrix: on/off duty x confirmed batch today or not x
 * assigned to a coverage area or not x the day's capacity cap reached or not.
 *
 * For each of the 16 rows it checks what the code does for:
 *   - can the rider set availability (on duty: go offline; off duty: go online)
 *   - does the rider count toward coverage (GET /admin/coverage)
 *   - is the rider eligible for a same-day (intraday) booking
 *   - is the rider eligible for route assignment: rider-eligibility.ts
 *     (manual PATCH /admin/batches/:id) and batch generation
 *
 * Expectations come from the code and docs/architecture/RIDER-COVERAGE.md.
 * Where docs/architecture/BUSINESS-RULES-AND-PROTOCOLS.md says something else
 * the cell is a DECISION for the product owner: it is recorded, not asserted.
 *
 *   D1  Intraday for an on-duty rider with no batch today. BUSINESS-RULES
 *       21.5: "Rider accepts but has no active batch -> New batch created".
 *       Code: refused ("No rider is out on a route today").
 *   D2  Intraday when the day's capacity cap is reached. BUSINESS-RULES 3.3:
 *       capacity is checked per delivery date for bookings, and 3.2 lists
 *       intraday as a booking mode. Code: IntradayService never checks it.
 *   D3  Going offline while holding a confirmed batch with an open delivery.
 *       BUSINESS-RULES 21.7: "Batch remains assigned; rider status changes to
 *       offline". Code: refused ("Cannot go offline while on an active route").
 *
 * "Has batch" means a confirmed batch for today with an open delivery stop:
 * the only kind both IntradayService (listForRider returns confirmed batches)
 * and RiderService.isOnActiveRoute act on. A draft batch counts as no batch.
 */

type Row = {
  n: number;
  onDuty: boolean;
  hasBatch: boolean;
  inArea: boolean;
  capReached: boolean;
};

const ROWS: Row[] = [];
for (const onDuty of [true, false])
  for (const hasBatch of [true, false])
    for (const inArea of [true, false])
      for (const capReached of [false, true])
        ROWS.push({
          n: ROWS.length + 1,
          onDuty,
          hasBatch,
          inArea,
          capReached,
        });

const AREA = 'Makati / BGC';
// 09:00 in Manila, well before the 20:00 same-day cutoff.
const NOW = new Date('2026-11-12T01:00:00.000Z');
const TODAY = '2026-11-12';

const label = (r: Row) =>
  `row ${String(r.n).padStart(2, '0')}: ${r.onDuty ? 'on duty ' : 'off duty'}, ` +
  `${r.hasBatch ? 'has batch' : 'no batch '}, ` +
  `${r.inArea ? 'in area ' : 'no area '}, ` +
  `${r.capReached ? 'cap reached' : 'under cap  '}`;

describe('Rider availability matrix over Postgres', () => {
  let app: INestApplication<App>;
  let pg: PgService;
  let store: AppStore;
  const decisions: string[] = [];
  const previousSecret = process.env.JWT_SECRET;
  const previousPush = process.env.PUSH_TRANSPORT;

  beforeAll(async () => {
    process.env.JWT_SECRET = 'rider-matrix-pg-test-secret';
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
    store = module.get(AppStore);
    jest
      .spyOn(module.get(ClockService), 'now')
      .mockImplementation(() => new Date(NOW));
  });

  afterAll(async () => {
    console.log(
      'Recorded DECISION cells (not asserted):\n' + decisions.join('\n'),
    );
    await app.close();
    if (previousSecret === undefined) delete process.env.JWT_SECRET;
    else process.env.JWT_SECRET = previousSecret;
    if (previousPush === undefined) delete process.env.PUSH_TRANSPORT;
    else process.env.PUSH_TRANSPORT = previousPush;
  });

  const http = () => request(app.getHttpServer());
  const messageOf = (body: unknown) =>
    JSON.stringify((body as { message?: unknown } | undefined)?.message ?? '');
  const bearer = (token: string) => ({ Authorization: `Bearer ${token}` });

  async function account(role: 'admin' | 'member' | 'rider', email: string) {
    const profile = await new PostgresProfileRepository(pg).create(
      memberInput({
        role,
        email,
        fullName: `${role} user`,
        passwordHash: await bcrypt.hash('Secret123!', 4),
      }),
    );
    const login = await http()
      .post('/auth/login')
      .send({ email, password: 'Secret123!' })
      .expect(201);
    return {
      profile,
      token: (login.body as { accessToken: string }).accessToken,
    };
  }

  async function todayOrder(senderId: string): Promise<Order> {
    const order = await new PostgresOrderRepository(pg).create(
      orderInput(senderId, {
        preferredPickupDate: TODAY,
        preferredDeliveryDate: TODAY,
        assignedHub: 'makati',
        currentStatus: 'confirmed',
      }),
    );
    const stops = new PostgresStopRepository(pg);
    for (const type of ['pickup', 'delivery'] as const) {
      await stops.create({
        orderId: order.id,
        type,
        scheduledDate: TODAY,
        address: type === 'pickup' ? order.pickupAddress : order.dropoffAddress,
        latitude: type === 'pickup' ? 14.5547 : 14.5649,
        longitude: type === 'pickup' ? 121.0244 : 121.03,
        contactName: 'Contact',
        contactNumber: '09170000004',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    }
    return order;
  }

  async function setUpRow(row: Row) {
    await truncateAll(pg);
    const admin = await account('admin', 'admin@example.test');
    const member = await account('member', 'member@example.test');
    const riderAccount = await account('rider', 'rider@example.test');
    const riders = new PostgresRiderProfileRepository(pg);
    const rider = await riders.create({
      profileId: riderAccount.profile.id,
      coverageZone: row.inArea ? [AREA] : [],
      isAvailable: row.onDuty,
    });

    // A fresh GPS fix 1 km from the pickup, so distance and staleness never
    // decide intraday eligibility here.
    await new PostgresRiderLocationRepository(pg).create({
      riderId: rider.id,
      latitude: 14.5547,
      longitude: 121.0244,
      recordedAt: NOW.toISOString(),
    });

    const batches = new PostgresBatchRepository(pg);
    if (row.hasBatch) {
      // Seeded as a confirmed, assigned order on a confirmed batch, the state
      // PATCH /admin/batches/:id { isConfirmed: true } leaves behind.
      const order = await todayOrder(member.profile.id);
      const batch = await batches.create({
        batchDate: TODAY,
        assignedHub: 'makati',
        assignedRiderId: rider.id,
        clusterLabel: 0,
        isManuallyCreated: true,
        isConfirmed: true,
        isRouteOptimized: true,
        stopCount: 2,
      });
      await pg.query(`UPDATE stops SET batch_id = $1 WHERE order_id = $2`, [
        batch.id,
        order.id,
      ]);
      await pg.query(
        `UPDATE orders SET current_status = 'assigned' WHERE id = $1`,
        [order.id],
      );
    }

    // An unbatched same-day booking for batch generation to place.
    const generateOrder = await todayOrder(member.profile.id);

    const { rows } = await pg.query<{ n: string }>(
      `SELECT count(*)::text AS n FROM orders
        WHERE preferred_delivery_date = $1 AND current_status <> 'cancelled'`,
      [TODAY],
    );
    const deliveriesToday = Number(rows[0].n);
    store.setSystemConfig(
      'daily_capacity_limit',
      row.capReached ? deliveriesToday : 1000,
    );

    return {
      admin,
      member,
      riderAccount,
      rider,
      generateOrder,
      deliveriesToday,
    };
  }

  function intradayBody() {
    return {
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.56,
      pickupLongitude: 121.0244,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.565,
      dropoffLongitude: 121.03,
      itemDescription: 'Box',
      itemLengthCm: 30,
      itemWidthCm: 20,
      itemHeightCm: 15,
      itemWeightKg: 1.5,
    };
  }

  for (const row of ROWS) {
    it(label(row), async () => {
      const ctx = await setUpRow(row);
      const record = (cell: string, observed: string) =>
        decisions.push(`${label(row)} | ${cell} | code does: ${observed}`);

      // Sanity: the cap dimension is what the row says it is.
      const limit = store.getSystemConfig<number>('daily_capacity_limit', 150);
      expect(ctx.deliveriesToday >= limit).toBe(row.capReached);

      // 1. Coverage. Only an approved, active rider assigned to the area
      //    counts; being online only decides covered vs no_rider_online.
      const coverage = await http()
        .get('/admin/coverage')
        .set(bearer(ctx.admin.token))
        .expect(200);
      const area = (
        coverage.body as {
          areas: Array<{
            name: string;
            status: string;
            activeRiderCount: number;
            onlineRiderCount: number;
          }>;
        }
      ).areas.find((a) => a.name === AREA)!;
      expect(area).toMatchObject(
        row.inArea
          ? {
              activeRiderCount: 1,
              onlineRiderCount: row.onDuty ? 1 : 0,
              status: row.onDuty ? 'covered' : 'no_rider_online',
            }
          : { activeRiderCount: 0, onlineRiderCount: 0, status: 'uncovered' },
      );

      // 2. Intraday eligibility.
      const intraday = await http()
        .post('/bookings/intraday')
        .set(bearer(ctx.member.token))
        .send(intradayBody());
      const intradayAccepted = intraday.status === 201;
      if (!row.onDuty) {
        expect(intraday.status).toBe(409);
      } else if (!row.hasBatch) {
        record(
          'D1 intraday with no batch',
          `${intraday.status} ${messageOf(intraday.body)}`,
        );
      } else if (row.capReached) {
        record(
          'D2 intraday at capacity',
          `${intraday.status}${intradayAccepted ? ' (accepted over the cap)' : ''}`,
        );
      } else {
        expect(intraday.status).toBe(201);
        expect(
          (intraday.body as { assignedRider: { riderId: string } })
            .assignedRider.riderId,
        ).toBe(ctx.rider.id);
      }

      // 3a. Route assignment, rider-eligibility.ts: an active rider can be
      //     assigned by hand whatever their duty, batch, area or the cap.
      expect(isAssignableRider(ctx.riderAccount.profile)).toBe(true);
      const draft = await new PostgresBatchRepository(pg).create({
        batchDate: TODAY,
        assignedHub: 'makati',
        clusterLabel: 9,
        isManuallyCreated: true,
        isConfirmed: false,
        isRouteOptimized: false,
        stopCount: 0,
      });
      await http()
        .patch(`/admin/batches/${draft.id}`)
        .set(bearer(ctx.admin.token))
        .send({ assignedRiderId: ctx.rider.id })
        .expect(200);

      // 3b. Batch generation only offers work to riders who are on duty.
      //     Area is a preference and an existing batch a penalty, neither a
      //     bar, and the cap is about bookings, not riders.
      const generated = await http()
        .post('/admin/batches/generate')
        .set(bearer(ctx.admin.token))
        .send({ date: TODAY, minStopsPerBatch: 1 })
        .expect(201);
      const batchesOut = (
        generated.body as {
          batches: Array<{ assignedRiderId?: string | null }>;
        }
      ).batches;
      expect(batchesOut.length).toBeGreaterThan(0);
      for (const batch of batchesOut) {
        expect(batch.assignedRiderId ?? null).toBe(
          row.onDuty ? ctx.rider.id : null,
        );
      }

      // 4. Setting availability, last because it changes the row's state.
      const toggle = await http()
        .patch('/rider/availability')
        .set(bearer(ctx.riderAccount.token))
        .send({ isAvailable: !row.onDuty });
      if (row.onDuty && row.hasBatch) {
        record(
          'D3 go offline on an active route',
          `${toggle.status} ${messageOf(toggle.body)}`,
        );
      } else {
        expect(toggle.status).toBe(200);
        expect((toggle.body as { isAvailable: boolean }).isAvailable).toBe(
          !row.onDuty,
        );
      }
    });
  }
});
