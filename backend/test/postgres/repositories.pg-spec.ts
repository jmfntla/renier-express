import { PgService } from '../../src/postgres/pg.service';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { PostgresDeviceTokenRepository } from '../../src/repositories/device-token.repository.postgres';
import { PostgresUnitOfWork } from '../../src/repositories/unit-of-work.postgres';
import { FcmService } from '../../src/modules/notification/fcm.service';
import { ConfigService } from '@nestjs/config';
import {
  closePg,
  createPgService,
  memberInput,
  orderInput,
  truncateAll,
} from './harness';

const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;
const DATE_KEY = /^\d{4}-\d{2}-\d{2}$/;

/**
 * Round-trips the Postgres repositories against a real database.
 *
 * The point is the *runtime* types. `store/types` declares every timestamp as
 * an ISO `string`, and callers sort them with `localeCompare` — but
 * node-postgres hands TIMESTAMPTZ back as a `Date` unless a type parser says
 * otherwise. A hand-written row fixture cannot catch that (the fixture author
 * writes whatever the interface claims); only the driver can.
 */
describe('Postgres repositories (integration)', () => {
  let pg: PgService;
  let profiles: PostgresProfileRepository;
  let orders: PostgresOrderRepository;

  beforeAll(() => {
    pg = createPgService();
    profiles = new PostgresProfileRepository(pg);
    orders = new PostgresOrderRepository(pg);
  });

  beforeEach(async () => {
    await truncateAll(pg);
  });

  afterAll(async () => {
    await closePg(pg);
  });

  it('profile onboarding completion survives a round trip through Postgres', async () => {
    const profile = await profiles.create(memberInput());
    expect(profile).toHaveProperty('onboardingCompletedAt', null);
    const completedAt = '2026-10-03T14:30:00.000Z';
    const patch = {
      onboardingCompletedAt: completedAt,
    };

    expect(await profiles.update(profile.id, patch)).toMatchObject({
      onboardingCompletedAt: completedAt,
    });
    expect(await profiles.getById(profile.id)).toMatchObject({
      onboardingCompletedAt: completedAt,
    });
  });

  describe('timestamps', () => {
    it('returns createdAt/updatedAt as ISO strings, not Date objects', async () => {
      const profile = await profiles.create(memberInput());

      expect(typeof profile.createdAt).toBe('string');
      expect(typeof profile.updatedAt).toBe('string');
      expect(profile.createdAt).toMatch(ISO);
    });

    it('survives the string sort that broke GET /admin/members', async () => {
      await profiles.create(memberInput());
      await profiles.create(memberInput());

      const all = await profiles.list();

      expect(all).toHaveLength(2);
      expect(() =>
        [...all].sort((left, right) =>
          right.createdAt.localeCompare(left.createdAt),
        ),
      ).not.toThrow();
    });

    it('returns a nullable timestamp as an ISO string when present', async () => {
      const member = await profiles.create(memberInput());
      const order = await orders.create(
        orderInput(member.id, {
          intradayExpiresAt: '2026-09-07T10:30:00.000Z',
        }),
      );

      expect(typeof order.intradayExpiresAt).toBe('string');
      expect(order.intradayExpiresAt).toBe('2026-09-07T10:30:00.000Z');
    });

    it('leaves a nullable timestamp undefined when absent', async () => {
      const member = await profiles.create(memberInput());
      const order = await orders.create(orderInput(member.id));

      expect(order.intradayExpiresAt).toBeUndefined();
      expect(order.cancelledAt).toBeUndefined();
    });
  });

  describe('date keys', () => {
    // globalSetup pins TZ=Asia/Manila. Parsing a DATE into a local-midnight
    // Date and re-serializing it as UTC slides it to the previous day from any
    // positive-offset zone, so this assertion is only meaningful under a
    // non-UTC TZ — which is exactly why the suite pins one.
    it('round-trips a DATE column with no timezone shift', async () => {
      const member = await profiles.create(memberInput());
      const order = await orders.create(
        orderInput(member.id, {
          preferredPickupDate: '2026-09-07',
          preferredDeliveryDate: '2026-09-08',
        }),
      );

      expect(order.preferredPickupDate).toBe('2026-09-07');
      expect(order.preferredDeliveryDate).toBe('2026-09-08');
      expect(order.preferredPickupDate).toMatch(DATE_KEY);
    });

    it('reads the same date key back out of a query', async () => {
      const member = await profiles.create(memberInput());
      await orders.create(
        orderInput(member.id, { preferredDeliveryDate: '2026-09-08' }),
      );

      const [found] = await orders.list();

      expect(found.preferredDeliveryDate).toBe('2026-09-08');
      expect(await orders.countForDeliveryDate('2026-09-08')).toBe(1);
    });

    // `current_status` is the `order_status` enum, so the capacity filter has
    // to compare it as text -- a plain `= ANY($n::text[])` raises "operator
    // does not exist: order_status = text" and takes the whole capacity
    // endpoint down with a 500. Only a real database sees that.
    it('counts a delivery date without the cancelled orders on it', async () => {
      const member = await profiles.create(memberInput());
      for (const status of ['confirmed', 'out_for_delivery'] as const) {
        const order = await orders.create(
          orderInput(member.id, { preferredDeliveryDate: '2026-09-08' }),
        );
        await orders.update(order.id, { currentStatus: status });
      }
      const cancelled = await orders.create(
        orderInput(member.id, { preferredDeliveryDate: '2026-09-08' }),
      );
      await orders.update(cancelled.id, { currentStatus: 'cancelled' });

      expect(await orders.countForDeliveryDate('2026-09-08')).toBe(2);
    });
  });

  describe('numerics', () => {
    it('returns NUMERIC money columns as numbers', async () => {
      const member = await profiles.create(memberInput());
      const order = await orders.create(
        orderInput(member.id, {
          paymentOnDelivery: true,
          codAmount: 250.5,
          deliveryFeeAmount: 100,
          totalCollectionAmount: 350.5,
        }),
      );

      expect(typeof order.codAmount).toBe('number');
      expect(order.codAmount).toBe(250.5);
      expect(order.totalCollectionAmount).toBe(350.5);
    });

    it('defaults an omitted paymentOnDelivery instead of writing null', async () => {
      // payment_on_delivery is NOT NULL DEFAULT false while the field is
      // optional on CreateOrderInput. Memory mode just left it falsy, so
      // omitting it only ever failed against a real database.
      const member = await profiles.create(memberInput());
      const input = orderInput(member.id);
      delete (input as { paymentOnDelivery?: boolean }).paymentOnDelivery;

      const order = await orders.create(input);

      expect(order.paymentOnDelivery).toBe(false);
    });

    it('returns counts as numbers, not bigint strings', async () => {
      const member = await profiles.create(memberInput());
      await orders.create(orderInput(member.id));

      const page = await orders.listPage({ limit: 10, offset: 0 });

      expect(typeof page.total).toBe('number');
      expect(page.total).toBe(1);
      expect(typeof (await orders.countForDeliveryDate('2026-09-08'))).toBe(
        'number',
      );
    });
  });

  describe('updates', () => {
    it('builds valid SQL for a patch that touches no mapped column', async () => {
      const member = await profiles.create(memberInput());
      const order = await orders.create(orderInput(member.id));

      // An empty SET clause would render `UPDATE orders SET  WHERE id = $1`
      // and fail as a syntax error rather than a no-op.
      await expect(orders.update(order.id, {})).resolves.toMatchObject({
        id: order.id,
      });
      await expect(profiles.update(member.id, {})).resolves.toMatchObject({
        id: member.id,
      });
    });

    it('keeps timestamps as strings after an update', async () => {
      const member = await profiles.create(memberInput());
      const updated = await profiles.update(member.id, {
        registrationStatus: 'approved',
        isActive: false,
      });

      expect(typeof updated.updatedAt).toBe('string');
      expect(updated.updatedAt).toMatch(ISO);
      expect(updated.isActive).toBe(false);
    });
  });

  describe('booleans and enums', () => {
    it('maps them to their domain representations', async () => {
      const member = await profiles.create(memberInput());
      const order = await orders.create(
        orderInput(member.id, { timeWindowPreference: 'morning' }),
      );

      expect(typeof member.isActive).toBe('boolean');
      expect(member.role).toBe('member');
      expect(order.currentStatus).toBe('confirmed');
      expect(order.timeWindowPreference).toBe('morning');
      expect(order.assignedHub).toBe('makati');
    });
  });

  /**
   * SQA BUG-007. `device_tokens` is unique per (profile, token), so a shared
   * phone's single FCM token used to stay active under every account that had
   * ever signed in on it.
   */
  describe('device token ownership', () => {
    let deviceTokens: PostgresDeviceTokenRepository;
    let fcm: FcmService;
    const PHONE = 'pg-shared-phone-token';

    beforeAll(() => {
      deviceTokens = new PostgresDeviceTokenRepository(pg);
      fcm = new FcmService(
        deviceTokens,
        new ConfigService({ PUSH_TRANSPORT: 'log' }),
        new PostgresUnitOfWork(pg),
      );
    });

    async function activeOwners(token: string): Promise<string[]> {
      const { rows } = await pg.query<{ profile_id: string }>(
        'SELECT profile_id FROM device_tokens WHERE token = $1 AND is_active = true',
        [token],
      );
      return rows.map((row) => row.profile_id);
    }

    it('registering a token moves it off every other profile', async () => {
      const victor = await profiles.create(memberInput());
      const paolo = await profiles.create(memberInput());

      await fcm.registerToken(victor.id, PHONE, 'android');
      await fcm.registerToken(paolo.id, PHONE, 'android');

      // One token, one active owner. Victor's row is flagged, not deleted, so
      // retention still prunes it on its own schedule.
      expect(await activeOwners(PHONE)).toEqual([paolo.id]);
      expect(await deviceTokens.listForProfile(victor.id)).toEqual([]);
      expect(await deviceTokens.listAllForProfile(victor.id)).toHaveLength(1);

      // Victor signing back in takes it back.
      await fcm.registerToken(victor.id, PHONE, 'android');
      expect(await activeOwners(PHONE)).toEqual([victor.id]);
    });

    it("release only affects the caller's row", async () => {
      const victor = await profiles.create(memberInput());
      const paolo = await profiles.create(memberInput());
      for (const profile of [victor, paolo]) {
        await deviceTokens.upsert({
          profileId: profile.id,
          token: PHONE,
          platform: 'android',
          isActive: true,
        });
      }

      await fcm.releaseToken(victor.id, PHONE);

      expect(await activeOwners(PHONE)).toEqual([paolo.id]);
    });
  });
});
