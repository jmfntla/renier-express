import * as bcrypt from 'bcryptjs';
import { ConfigService } from '@nestjs/config';
import { PgService } from '../../src/postgres/pg.service';
import { PostgresAuthCodeRepository } from '../../src/repositories/auth-code.repository.postgres';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { InviteLinkRepository } from '../../src/repositories/invite-link.repository';
import { AuthCodeService } from '../../src/modules/auth/auth-code.service';
import { AuthService } from '../../src/modules/auth/auth.service';
import { MailService } from '../../src/modules/mail/mail.service';
import { LogMailTransport } from '../../src/modules/mail/transports/log.transport';
import { NotificationService } from '../../src/modules/notification/notification.service';
import { AppStore } from '../../src/store/app.store';
import { closePg, createPgService, memberInput, truncateAll } from './harness';

/**
 * The email-code flows against a real database.
 *
 * Every suite under `src/` runs the in-memory repositories, so none of them
 * sees the Postgres mappers, the `auth_code_purpose` enum round trip, the
 * `expires_at > now()` comparison the database (not JS) evaluates, or the
 * bcrypt-hash path that only postgres mode takes. That is the same blind spot
 * that let a `Date`-vs-`string` mismatch ship a 500 from `GET /admin/members`.
 */
describe('Email auth codes over Postgres (integration)', () => {
  let pg: PgService;
  let codes: PostgresAuthCodeRepository;
  let profiles: PostgresProfileRepository;
  let mail: LogMailTransport;
  let authCodes: AuthCodeService;
  let auth: AuthService;
  let previousJwtSecret: string | undefined;

  beforeAll(() => {
    // `signAuthToken` reads this at call time and throws without it. The
    // global setup pins PERSISTENCE_MODE but not this, and only the tests that
    // actually mint a token need it.
    previousJwtSecret = process.env.JWT_SECRET;
    process.env.JWT_SECRET = 'pg-integration-secret';

    pg = createPgService();
    codes = new PostgresAuthCodeRepository(pg);
    profiles = new PostgresProfileRepository(pg);
    mail = new LogMailTransport();
    authCodes = new AuthCodeService(
      codes,
      new MailService(mail, new ConfigService()),
    );
    auth = new AuthService(
      new AppStore(),
      profiles,
      {} as unknown as InviteLinkRepository,
      {
        get: (key: string) =>
          key === 'PERSISTENCE_MODE' ? 'postgres' : undefined,
      } as unknown as ConfigService,
      { notify: () => undefined } as unknown as NotificationService,
      authCodes,
    );
  });

  beforeEach(async () => {
    await truncateAll(pg);
    mail.clear();
  });

  afterAll(async () => {
    if (previousJwtSecret === undefined) {
      delete process.env.JWT_SECRET;
    } else {
      process.env.JWT_SECRET = previousJwtSecret;
    }
    await closePg(pg);
  });

  /** Digits out of the mail the member would have opened. */
  function codeSentTo(email: string): string {
    return /\b(\d{6})\b/.exec(mail.lastTo(email)!.text)![1];
  }

  describe('the repository mapper', () => {
    it('round-trips every column, timestamps included', async () => {
      const profile = await profiles.create(memberInput());
      const expiresAt = new Date(Date.now() + 600_000).toISOString();

      const created = await codes.create({
        profileId: profile.id,
        purpose: 'password_reset',
        codeHash: await bcrypt.hash('048213', 10),
        targetEmail: profile.email,
        expiresAt,
      });

      expect(created.purpose).toBe('password_reset');
      expect(created.attempts).toBe(0);
      expect(created.consumedAt).toBeUndefined();
      // Declared `string` in store/types; node-postgres hands back a `Date`
      // unless the TIMESTAMPTZ parser in pg.service is doing its job.
      expect(typeof created.createdAt).toBe('string');
      expect(typeof created.expiresAt).toBe('string');
      expect(new Date(created.expiresAt).toISOString()).toBe(expiresAt);
    });

    it('treats an expired code as not live, by the database clock', async () => {
      const profile = await profiles.create(memberInput());
      await codes.create({
        profileId: profile.id,
        purpose: 'password_reset',
        codeHash: await bcrypt.hash('048213', 10),
        targetEmail: profile.email,
        expiresAt: new Date(Date.now() - 1000).toISOString(),
      });

      expect(
        await codes.findLive(profile.id, 'password_reset'),
      ).toBeUndefined();
      // Still the newest one, which is what the resend cooldown counts from.
      expect(await codes.findLatest(profile.id, 'password_reset')).toBeDefined();
    });

    it('keeps purposes apart', async () => {
      const profile = await profiles.create(memberInput());
      await authCodes.issue(profile.id, 'email_verify', profile.email);

      expect(
        await codes.findLive(profile.id, 'password_reset'),
      ).toBeUndefined();
      expect(await codes.findLive(profile.id, 'email_verify')).toBeDefined();
    });

    it('counts attempts and retires codes on consume and invalidate', async () => {
      const profile = await profiles.create(memberInput());
      await authCodes.issue(profile.id, 'password_reset', profile.email);
      const live = (await codes.findLive(profile.id, 'password_reset'))!;

      expect(await codes.recordAttempt(live.id)).toBe(1);
      expect(await codes.recordAttempt(live.id)).toBe(2);

      await codes.consume(live.id);
      expect(
        await codes.findLive(profile.id, 'password_reset'),
      ).toBeUndefined();

      await authCodes.issue(profile.id, 'password_reset', profile.email);
      await codes.invalidateAll(profile.id, 'password_reset');
      expect(
        await codes.findLive(profile.id, 'password_reset'),
      ).toBeUndefined();
    });

    it('goes with the profile it belongs to', async () => {
      const profile = await profiles.create(memberInput());
      await authCodes.issue(profile.id, 'password_reset', profile.email);

      // The simulation teardown and the test-support reset both delete
      // profiles last and rely on this cascade rather than listing the table.
      await pg.query('DELETE FROM profiles WHERE id = $1', [profile.id]);

      const { rows } = await pg.query<{ count: string }>(
        'SELECT count(*)::text AS count FROM auth_codes',
      );
      expect(rows[0].count).toBe('0');
    });
  });

  describe('the profile columns', () => {
    it('round-trips and, importantly, clears', async () => {
      const profile = await profiles.create(memberInput());
      expect(profile.emailVerifiedAt).toBeUndefined();

      const verified = await profiles.update(profile.id, {
        emailVerifiedAt: new Date().toISOString(),
        pendingEmail: 'new.address@example.test',
      });
      expect(typeof verified.emailVerifiedAt).toBe('string');
      expect(verified.pendingEmail).toBe('new.address@example.test');

      // `null` is UpdateProfileInput's "clear this" signal. `undefined` skips
      // the column instead, so getting these two confused would leave a
      // confirmed change still advertising a pending address.
      const cleared = await profiles.update(profile.id, { pendingEmail: null });
      expect(cleared.pendingEmail).toBeUndefined();
      expect(cleared.emailVerifiedAt).toBeDefined();
    });
  });

  describe('the reset flow end to end', () => {
    it('sets a bcrypt hash the member can log in with', async () => {
      const profile = await profiles.create(
        memberInput({ passwordHash: await bcrypt.hash('OldPass123!', 10) }),
      );

      await auth.forgotPassword(profile.email);
      await auth.resetPassword({
        email: profile.email,
        code: codeSentTo(profile.email),
        newPassword: 'FreshPass456!',
      });

      // Postgres mode writes a hash, not the plaintext the memory store keeps,
      // so this is the only place that proves the reset produced a usable one.
      const found = await profiles.getByEmailWithHash(profile.email);
      expect(await bcrypt.compare('FreshPass456!', found!.passwordHash!)).toBe(
        true,
      );
      await expect(
        auth.login({ email: profile.email, password: 'FreshPass456!' }),
      ).resolves.toMatchObject({ tokenType: 'Bearer' });
    });

    it('revokes tokens and settles the unverified email', async () => {
      const profile = await profiles.create(
        memberInput({ passwordHash: await bcrypt.hash('OldPass123!', 10) }),
      );

      await auth.forgotPassword(profile.email);
      await auth.resetPassword({
        email: profile.email,
        code: codeSentTo(profile.email),
        newPassword: 'FreshPass456!',
      });

      const after = await profiles.getById(profile.id);
      expect(after!.tokenVersion).toBeGreaterThan(profile.tokenVersion);
      expect(after!.emailVerifiedAt).toBeTruthy();
    });

    it('refuses a code that was already spent', async () => {
      const profile = await profiles.create(
        memberInput({ passwordHash: await bcrypt.hash('OldPass123!', 10) }),
      );
      await auth.forgotPassword(profile.email);
      const code = codeSentTo(profile.email);

      await auth.resetPassword({
        email: profile.email,
        code,
        newPassword: 'FreshPass456!',
      });

      await expect(
        auth.resetPassword({
          email: profile.email,
          code,
          newPassword: 'Different789!',
        }),
      ).rejects.toThrow(/incorrect or has expired/i);
    });

    it('refuses a code issued before suspension and keeps the old password', async () => {
      const profile = await profiles.create(
        memberInput({ passwordHash: await bcrypt.hash('OldPass123!', 10) }),
      );
      await auth.forgotPassword(profile.email);
      const code = codeSentTo(profile.email);
      const issued = await codes.findLatest(profile.id, 'password_reset');
      await profiles.update(profile.id, { isActive: false });

      await expect(
        auth.resetPassword({
          email: profile.email,
          code,
          newPassword: 'FreshPass456!',
        }),
      ).rejects.toThrow(
        'That code is incorrect or has expired. Request a new one.',
      );

      const found = await profiles.getByEmailWithHash(profile.email);
      expect(await bcrypt.compare('OldPass123!', found!.passwordHash!)).toBe(
        true,
      );
      const after = await profiles.getById(profile.id);
      expect(after!.tokenVersion).toBe(profile.tokenVersion);
      expect(after!.emailVerifiedAt).toBe(profile.emailVerifiedAt);
      expect(await codes.findLatest(profile.id, 'password_reset')).toEqual(
        issued,
      );
      expect(await codes.findLive(profile.id, 'password_reset')).toMatchObject({
        id: issued!.id,
      });
    });

    it('sends nothing to a suspended profile that asks for a reset', async () => {
      const profile = await profiles.create(
        memberInput({ passwordHash: await bcrypt.hash('OldPass123!', 10) }),
      );
      await profiles.update(profile.id, { isActive: false });
      mail.clear();

      await auth.forgotPassword(profile.email);

      expect(mail.lastTo(profile.email)).toBeUndefined();
    });

    it('matches the email case-insensitively, as login does', async () => {
      const profile = await profiles.create(
        memberInput({ passwordHash: await bcrypt.hash('OldPass123!', 10) }),
      );

      await auth.forgotPassword(profile.email.toUpperCase());

      expect(mail.lastTo(profile.email)).toBeDefined();
    });
  });
});
