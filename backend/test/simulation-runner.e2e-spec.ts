import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import { App } from 'supertest/types';
import { ClockService } from '../src/common/clock/clock.service';
import { philippineDateKey } from '../src/common/utils/philippine-time';
import { OrderRepository } from '../src/repositories/order.repository';
import { ProfileRepository } from '../src/repositories/profile.repository';
import { RiderProfileRepository } from '../src/repositories/rider-profile.repository';
import {
  RunState,
  ScenarioRunner,
  SEED_EMAIL_DOMAIN,
} from '../src/modules/simulation/scenario.runner';

/**
 * Exercises the seeder against the real dependency graph rather than mocks:
 * the clock actually moves, bookings go through BookingService validation, and
 * status changes go through the transition rules.
 *
 * Runs in memory mode with a deliberately small scenario so it stays fast.
 */
describe('scenario runner', () => {
  jest.setTimeout(180_000);

  let app: INestApplication<App>;
  let runner: ScenarioRunner;
  let clock: ClockService;
  let profiles: ProfileRepository;
  let riderProfiles: RiderProfileRepository;
  let orders: OrderRepository;

  const TAG = 'sim-runner-spec';

  beforeAll(async () => {
    process.env.SIMULATION_ENABLED = 'true';
    process.env.PERSISTENCE_MODE = 'memory';
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const { AppModule } = require('../src/app.module') as {
      AppModule: new () => unknown;
    };
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = moduleRef.createNestApplication();
    await app.init();

    runner = app.get(ScenarioRunner);
    clock = app.get(ClockService);
    profiles = app.get(ProfileRepository);
    riderProfiles = app.get(RiderProfileRepository);
    orders = app.get(OrderRepository);
  });

  afterAll(async () => {
    clock.reset('spec');
    delete process.env.SIMULATION_ENABLED;
    await app?.close();
  });

  async function waitFor(run: RunState): Promise<RunState> {
    const deadline = Date.now() + 170_000;
    while (run.status === 'running' && Date.now() < deadline) {
      await new Promise((resolve) => setTimeout(resolve, 50));
    }
    return run;
  }

  it('reports planned counts on a dry run without writing anything', async () => {
    const before = (await orders.list()).length;
    const run = await waitFor(
      runner.start({
        tag: 'sim-dry-run-spec',
        dryRun: true,
        daysBack: 2,
        daysForward: 1,
      }),
    );

    expect(run.status).toBe('done');
    expect(run.counts.orders).toBeGreaterThan(0);
    expect((await orders.list()).length).toBe(before);
  });

  it('seeds six riders spanning every coverage bucket', async () => {
    const run = await waitFor(
      runner.start({
        tag: TAG,
        daysBack: 1,
        daysForward: 1,
        memberCount: 5,
        ordersPerDay: 3,
      }),
    );

    expect(run.error).toBeUndefined();
    expect(run.status).toBe('done');

    const seededRiders = (await profiles.listByRole('rider')).filter(
      (profile) => profile.email.endsWith(`@${SEED_EMAIL_DOMAIN}`),
    );
    expect(seededRiders).toHaveLength(6);

    const zones = await Promise.all(
      seededRiders.map(async (profile) => {
        const rider = await riderProfiles.getByProfileId(profile.id);
        return rider?.coverageZone ?? [];
      }),
    );
    // Every rider got zones written — the field that previously had no writer.
    expect(zones.every((zone) => zone.length > 0)).toBe(true);
  });

  it('tags every row it writes with the run tag', async () => {
    const seeded = (await orders.list()).filter(
      (order) => order.testRunId === TAG,
    );
    expect(seeded.length).toBeGreaterThan(0);

    const seededProfiles = (await profiles.list()).filter(
      (profile) => profile.testRunId === TAG,
    );
    expect(seededProfiles.length).toBeGreaterThan(0);
  });

  it('produces orders across several distinct statuses', async () => {
    const seeded = (await orders.list()).filter(
      (order) => order.testRunId === TAG,
    );
    const statuses = new Set(seeded.map((order) => order.currentStatus));
    // A seed that leaves everything at order_placed tests nothing.
    expect(statuses.size).toBeGreaterThan(1);
  });

  it('leaves future-dated bookings pending rather than delivering them', async () => {
    const today = philippineDateKey(clock.now());
    const future = (await orders.list()).filter(
      (order) => order.testRunId === TAG && order.preferredDeliveryDate > today,
    );
    for (const order of future) {
      expect(['order_placed', 'confirmed']).toContain(order.currentStatus);
    }
  });

  it('restores the clock offset it started from', () => {
    // The runner moves the clock day by day; leaving it parked wherever the
    // loop stopped would silently change "now" for whoever seeded next.
    expect(clock.offsetMs).toBe(0);
  });

  it('refuses a teardown tag too short to be a real one', async () => {
    await expect(runner.teardown('sim')).rejects.toThrow(
      /at least 8 characters/,
    );
    await expect(runner.teardown('')).rejects.toThrow(/at least 8 characters/);
  });
});
