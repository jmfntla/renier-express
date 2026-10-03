import { readFileSync } from 'fs';
import { join } from 'path';
import { PgService } from '../../src/postgres/pg.service';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { PostgresReferenceCodeRepository } from '../../src/repositories/reference-code.repository.postgres';
import {
  closePg,
  createPgService,
  memberInput,
  orderInput,
  truncateAll,
} from './harness';

const RESYNC_SQL = readFileSync(
  join(
    __dirname,
    '../../db/migrations/0010_resync_reference_code_counters.sql',
  ),
  'utf8',
);

/**
 * Migration 0010 moves each day's counter past codes that intra-day bookings
 * issued without touching it. The suite migrates an empty database, where the
 * statement is a no-op, so these re-run it over seeded rows.
 */
describe('reference code counter resync (integration)', () => {
  let pg: PgService;
  let profiles: PostgresProfileRepository;
  let orders: PostgresOrderRepository;
  let referenceCodes: PostgresReferenceCodeRepository;

  beforeAll(() => {
    pg = createPgService();
    profiles = new PostgresProfileRepository(pg);
    orders = new PostgresOrderRepository(pg);
    referenceCodes = new PostgresReferenceCodeRepository(pg);
  });

  beforeEach(async () => {
    await truncateAll(pg);
  });

  afterAll(async () => {
    await closePg(pg);
  });

  async function seedCodes(...codes: string[]) {
    const member = await profiles.create(memberInput());
    for (const referenceCode of codes) {
      await orders.create(orderInput(member.id, { referenceCode }));
    }
  }

  it('moves a lagging counter past the highest issued suffix', async () => {
    // regular (counter 1) then the old intra-day path (count + 1 = 0002).
    await seedCodes('RE-20261004-0001', 'RE-20261004-0002');
    await pg.query(
      `INSERT INTO reference_code_counters (date_key, next_value)
       VALUES ('20261004', 1)`,
    );

    await pg.query(RESYNC_SQL);

    expect(await referenceCodes.nextSequence('20261004')).toBe(3);
  });

  it('keeps a counter that is already ahead', async () => {
    await seedCodes('RE-20261004-0001');
    await pg.query(
      `INSERT INTO reference_code_counters (date_key, next_value)
       VALUES ('20261004', 9)`,
    );

    await pg.query(RESYNC_SQL);

    expect(await referenceCodes.nextSequence('20261004')).toBe(10);
  });

  it('creates a counter for a day that has codes but none', async () => {
    await seedCodes('RE-20261003-0004', 'RE-SEED-20261003-001');

    await pg.query(RESYNC_SQL);

    expect(await referenceCodes.nextSequence('20261003')).toBe(5);
  });

  it('ignores codes outside the RE-YYYYMMDD-NNNN shape', async () => {
    await seedCodes('RE-SEED-20261004-001', 'RE-TEST-ABCDEFGH');

    await pg.query(RESYNC_SQL);

    const { rows } = await pg.query(
      'SELECT date_key FROM reference_code_counters',
    );
    expect(rows).toEqual([]);
  });
});
