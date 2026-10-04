import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { App } from 'supertest/types';
import { ClockService } from '../../src/common/clock/clock.service';
import { PgService } from '../../src/postgres/pg.service';
import { RestorePointService } from '../../src/modules/simulation/restore-point.service';
import { detachJournalTriggers } from '../../src/modules/simulation/restore-point';
import { closePg, truncateAll } from './harness';

/**
 * The service layer, against a real database, for the two things the SQL
 * cannot be held responsible for.
 *
 * `system_config` is read out of `AppStore` and only *written through* to
 * Postgres, so a rollback that reverts the rows leaves the process still
 * serving the values it just undid. The simulated clock offset is the one you
 * notice immediately: the row is gone, the panel keeps reporting `+5d`, and
 * nothing short of a restart disagrees with it. Reverting a row is not the
 * same as reverting the system's behaviour, and this is where the difference
 * shows up.
 */
describe('restore point service (postgres)', () => {
  let app: INestApplication<App>;
  let pg: PgService;
  let service: RestorePointService;
  let clock: ClockService;

  beforeAll(async () => {
    process.env.SIMULATION_ENABLED = 'true';
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const { AppModule } = require('../../src/app.module') as {
      AppModule: new () => unknown;
    };
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = moduleRef.createNestApplication();
    await app.init();

    pg = moduleRef.get(PgService);
    service = moduleRef.get(RestorePointService);
    clock = moduleRef.get(ClockService);
  });

  afterAll(async () => {
    clock.reset('spec');
    delete process.env.SIMULATION_ENABLED;
    await app?.close();
    await closePg(pg);
  });

  beforeEach(async () => {
    await detachJournalTriggers(pg);
    await truncateAll(pg);
    clock.reset('spec');
  });

  it('puts the simulated clock back without needing a restart', async () => {
    const point = await service.start('clock window', 'spec');

    clock.advanceMs(5 * 86_400_000, 'spec');
    expect(clock.offsetMs).toBe(5 * 86_400_000);

    await service.rollback(point.id, 'clock window', 'spec');

    // What the operator sees, immediately, with no restart: business time is
    // back on the wall clock.
    expect(clock.offsetMs).toBe(0);
    expect(clock.state().offsetLabel).toBe('none');

    // And the persisted copy agrees, so a later restart does not resurrect it.
    // Asserted as a value rather than an absence: the clock move persists
    // through a fire-and-forget write, so whether the journal caught the row
    // at all is a race — what must hold either way is that nothing left
    // behind still says the clock is moved.
    const { rows } = await pg.query<{ value: number }>(
      `SELECT value FROM system_config WHERE key = 'simulation_offset_ms'`,
    );
    expect(Number(rows[0]?.value ?? 0)).toBe(0);
  });

  it('restores a setting the window changed rather than created', async () => {
    // A key that already had a value takes the other path through the cache
    // rebuild: it has to come back as its old value, not as the seeded default
    // and not as the simulated one.
    await pg.query(
      `INSERT INTO system_config (key, value) VALUES ('daily_capacity_limit', '90'::jsonb)
         ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value`,
    );
    const point = await service.start('settings window', 'spec');

    await pg.query(
      `UPDATE system_config SET value = '25'::jsonb WHERE key = 'daily_capacity_limit'`,
    );

    await service.rollback(point.id, 'settings window', 'spec');

    const { rows } = await pg.query<{ value: number }>(
      `SELECT value FROM system_config WHERE key = 'daily_capacity_limit'`,
    );
    expect(Number(rows[0].value)).toBe(90);
  });

  it('refuses a rollback whose confirmation does not match the label', async () => {
    const point = await service.start('typed confirmation', 'spec');
    await expect(
      service.rollback(point.id, 'typed confirmaton', 'spec'),
    ).rejects.toThrow(/confirmLabel/);
    // Still open, so the typo cost nothing.
    expect((await service.open())?.id).toBe(point.id);
    await service.release(point.id, 'spec');
  });

  it('reports no open window once one is closed', async () => {
    expect(await service.open()).toBeUndefined();
    const point = await service.start('short window', 'spec');
    expect((await service.open())?.label).toBe('short window');
    await service.release(point.id, 'spec');
    expect(await service.open()).toBeUndefined();
  });
});
