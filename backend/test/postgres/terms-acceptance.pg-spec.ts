import { PgService } from '../../src/postgres/pg.service';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { CURRENT_TERMS_VERSION } from '../../src/common/legal/terms';
import { closePg, createPgService, memberInput, truncateAll } from './harness';

describe('Terms acceptance Postgres mapping', () => {
  let pg: PgService;
  let profiles: PostgresProfileRepository;
  beforeAll(() => {
    pg = createPgService();
    profiles = new PostgresProfileRepository(pg);
  });
  beforeEach(async () => { await truncateAll(pg); });
  afterAll(async () => { await closePg(pg); });

  it('leaves legacy profiles null and round-trips insert and patch fields', async () => {
    const legacy = await profiles.create(memberInput());
    expect(legacy.termsVersionAccepted).toBeNull();
    expect(legacy.termsAcceptedAt).toBeNull();
    const acceptedAt = '2026-11-08T12:00:00.000Z';
    const created = await profiles.create(memberInput({
      termsVersionAccepted: CURRENT_TERMS_VERSION, termsAcceptedAt: acceptedAt,
    }));
    const read = await profiles.getById(created.id);
    expect(read?.termsVersionAccepted).toBe(CURRENT_TERMS_VERSION);
    expect(read?.termsAcceptedAt).toBe(acceptedAt);
    await profiles.update(legacy.id, {
      termsVersionAccepted: CURRENT_TERMS_VERSION, termsAcceptedAt: acceptedAt,
    });
    expect(await profiles.getById(legacy.id)).toMatchObject({
      termsVersionAccepted: CURRENT_TERMS_VERSION, termsAcceptedAt: acceptedAt,
    });
    await profiles.update(legacy.id, {
      termsVersionAccepted: null, termsAcceptedAt: null,
    });
    expect(await profiles.getById(legacy.id)).toMatchObject({
      termsVersionAccepted: null, termsAcceptedAt: null,
    });
  });
});
