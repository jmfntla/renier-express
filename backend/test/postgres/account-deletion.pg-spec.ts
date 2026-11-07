import { Test, TestingModule } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';
import { ExecutionContext } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import { AppModule } from '../../src/app.module';
import { PgService } from '../../src/postgres/pg.service';
import { ProfileRepository } from '../../src/repositories/profile.repository';
import { DeletionRequestRepository } from '../../src/repositories/deletion-request.repository';
import { AccountDeletionService } from '../../src/modules/account-deletion/account-deletion.service';
import { AuthGuard } from '../../src/common/guards/auth.guard';
import { signAuthToken } from '../../src/common/auth/jwt';
import { AppStore } from '../../src/store/app.store';
import { teardownSeededRun } from '../../src/modules/simulation/teardown';
import { MailService } from '../../src/modules/mail/mail.service';
import { closePg, memberInput, truncateAll } from './harness';

describe('Account deletion over Postgres', () => {
  let module: TestingModule;
  let pg: PgService;
  let profiles: ProfileRepository;
  let requests: DeletionRequestRepository;
  let service: AccountDeletionService;
  const oldSecret = process.env.JWT_SECRET;
  const oldMode = process.env.PERSISTENCE_MODE;
  beforeAll(async () => {
    process.env.PERSISTENCE_MODE = 'postgres';
    process.env.JWT_SECRET = 'account-deletion-pg-test-secret';
    module = await Test.createTestingModule({ imports: [AppModule] }).compile();
    pg = module.get(PgService);
    profiles = module.get(ProfileRepository);
    requests = module.get(DeletionRequestRepository);
    service = module.get(AccountDeletionService);
    jest
      .spyOn(module.get(MailService), 'sendAccountDeleted')
      .mockResolvedValue(true);
  });
  beforeEach(async () => {
    await truncateAll(pg);
  });
  afterAll(async () => {
    jest.restoreAllMocks();
    await closePg(pg);
    await module.close();
    if (oldSecret === undefined) delete process.env.JWT_SECRET;
    else process.env.JWT_SECRET = oldSecret;
    if (oldMode === undefined) delete process.env.PERSISTENCE_MODE;
    else process.env.PERSISTENCE_MODE = oldMode;
  });
  it('anonymizes two profiles without violating NOT NULL or unique email constraints', async () => {
    const admin = await profiles.create(memberInput({ role: 'admin' }));
    for (let i = 0; i < 2; i++) {
      const p = await profiles.create(
        memberInput({
          passwordHash: await bcrypt.hash('secret', 4),
          avatarPath: undefined,
          emailVerifiedAt: new Date().toISOString(),
          dcphIdPhotoPath: 'private.jpg',
          rejectionReason: 'old',
        }),
      );
      // Avoid any storage call: the mapper is the subject of this test.
      await pg.query(
        'UPDATE profiles SET dcph_id_photo_path=NULL, avatar_path=NULL WHERE id=$1',
        [p.id],
      );
      const row = await service.request(p, { currentPassword: 'secret' });
      await service.approve(row.id, admin);
      const updated = await profiles.getById(p.id);
      expect(updated).toMatchObject({
        fullName: 'Deleted user',
        email: `deleted-${p.id}@deleted.invalid`,
        contactNumber: '',
        isActive: false,
        tokenVersion: 1,
        registrationStatus: 'rejected',
        deletedAt: expect.any(String),
      });
      const { rows } = await pg.query(
        'SELECT password_hash, pending_email, email_verified_at, avatar_path, dcph_id_photo_path, rejection_reason FROM profiles WHERE id=$1',
        [p.id],
      );
      expect(Object.values(rows[0])).toEqual([
        null,
        null,
        null,
        null,
        null,
        null,
      ]);
    }
  });
  it('maps deleted_at on insert and update, filters deleted rosters, and checks shared images', async () => {
    const deletedAt = '2030-02-01T00:00:00.000Z';
    const first = await profiles.create(memberInput({ deletedAt }));
    const second = await profiles.create(memberInput());
    expect(first.deletedAt).toBe(deletedAt);
    expect(
      (await profiles.listByRole('member')).some((p) => p.id === first.id),
    ).toBe(false);
    await profiles.update(second.id, {
      deletedAt,
      avatarPath: '1700000000000.jpg',
      dcphIdPhotoPath: '1700000000001.jpg',
    });
    expect((await profiles.getById(second.id))?.deletedAt).toBe(deletedAt);
    expect(
      await profiles.isImagePathReferenced(
        'avatars',
        '1700000000000.jpg',
        first.id,
      ),
    ).toBe(true);
    expect(
      await profiles.isImagePathReferenced(
        'avatars',
        '1700000000000.jpg',
        second.id,
      ),
    ).toBe(false);
    expect(
      await profiles.isImagePathReferenced(
        'dcph-ids',
        '1700000000001.jpg',
        first.id,
      ),
    ).toBe(true);
    expect(
      await profiles.isImagePathReferenced(
        'dcph-ids',
        '1700000000000.jpg',
        first.id,
      ),
    ).toBe(false);
    await expect(
      profiles.anonymize('00000000-0000-4000-8000-000000000000', deletedAt),
    ).resolves.toBeUndefined();
  });
  it('enforces one pending request, then permits another after cancellation', async () => {
    const p = await profiles.create(memberInput());
    const row = await requests.create({
      profileId: p.id,
      reason: null,
      testRunId: 'pg-deletion-test',
    });
    expect(row.testRunId).toBe('pg-deletion-test');
    expect(typeof row.requestedAt).toBe('string');
    await expect(
      requests.create({ profileId: p.id, reason: 'duplicate' }),
    ).rejects.toMatchObject({ code: '23505' });
    await service.cancel(p);
    await expect(
      requests.create({ profileId: p.id, reason: 'again' }),
    ).resolves.toMatchObject({ status: 'pending' });
  });
  it('rejects the previously issued JWT after approval', async () => {
    const p = await profiles.create(
      memberInput({ passwordHash: await bcrypt.hash('secret', 4) }),
    );
    const admin = await profiles.create(memberInput({ role: 'admin' }));
    const token = signAuthToken(p.id, p.tokenVersion).token;
    const req = { headers: { authorization: `Bearer ${token}` } };
    const context = {
      switchToHttp: () => ({ getRequest: () => req }),
    } as unknown as ExecutionContext;
    const guard = new AuthGuard(
      module.get(AppStore),
      profiles,
      new ConfigService({ PERSISTENCE_MODE: 'postgres' }),
    );
    expect(await guard.canActivate(context)).toBe(true);
    const row = await service.request(p, { currentPassword: 'secret' });
    await service.approve(row.id, admin);
    await expect(guard.canActivate(context)).rejects.toMatchObject({
      status: 401,
    });
    // Re-activation cannot resurrect the old token: token_version was advanced.
    await profiles.update(p.id, { isActive: true });
    await expect(guard.canActivate(context)).rejects.toMatchObject({
      status: 401,
    });
  });
  it('cascades requester deletion during simulation teardown and nulls deleted reviewers', async () => {
    const tag = 'account-deletion-pg-teardown';
    const tagged = await profiles.create(memberInput({ testRunId: tag }));
    const survivor = await profiles.create(memberInput());
    const row = await requests.create({ profileId: tagged.id, reason: null });
    const reviewed = await requests.create({
      profileId: survivor.id,
      reason: 'keep',
    });
    await requests.decide(reviewed.id, {
      status: 'rejected',
      decidedAt: new Date().toISOString(),
      decidedBy: tagged.id,
      decisionNote: 'no',
    });
    await teardownSeededRun(pg, tag);
    expect(await requests.getById(row.id)).toBeUndefined();
    expect((await requests.getById(reviewed.id))?.decidedBy).toBeNull();
  });
  it('attaches the journal trigger to requests when a restore point is open', async () => {
    const p = await profiles.create(memberInput());
    await pg.query(
      "SELECT renier_sim_open_restore_point('deletion-test', 'test', 0)",
    );
    try {
      await requests.create({ profileId: p.id, reason: 'journal this' });
      const { rows } = await pg.query(
        "SELECT table_name FROM simulation_journal WHERE table_name='deletion_requests'",
      );
      expect(rows).toHaveLength(1);
    } finally {
      await pg.query(
        "SELECT renier_sim_release_restore_point(renier_sim_open_point_id(), 'test')",
      );
      await pg.query('SELECT renier_sim_detach_triggers()');
    }
  });
});
