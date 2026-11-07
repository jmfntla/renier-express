import { CURRENT_TERMS_VERSION } from '../../common/legal/terms';
import { AuthCodeRepository } from '../../repositories/auth-code.repository';
import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryAuthCodeRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  inMemoryProfileRepositoryProvider,
} from '../../repositories/testing';
import { MailService } from '../mail/mail.service';
import { MailTransport } from '../mail/mail-transport';
import { LogMailTransport } from '../mail/transports/log.transport';
import { AuthCodeService } from './auth-code.service';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { InMemoryInviteLinkRepository } from '../../repositories/invite-link.repository.memory';
import { AuthService } from './auth.service';

const inMemoryInviteLinkRepositoryProvider = {
  provide: InviteLinkRepository,
  useClass: InMemoryInviteLinkRepository,
};

// Mail is captured in memory rather than sent, so the specs can read the code
// a member would have received without touching the network.
const logMailTransportProvider = {
  provide: MailTransport,
  useClass: LogMailTransport,
};

describe('AuthService', () => {
  let store: AppStore;
  let service: AuthService;
  let mail: LogMailTransport;
  let codes: AuthCodeRepository;
  let authCodes: AuthCodeService;
  let notifications: NotificationService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryProfileRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryInviteLinkRepositoryProvider,
        inMemoryAuthCodeRepositoryProvider,
        logMailTransportProvider,
        MailService,
        AuthCodeService,
        NotificationService,
        {
          provide: ConfigService,
          useValue: {
            get: (key: string) => {
              if (key === 'USE_IN_MEMORY_STORE') return 'true';
              return undefined;
            },
          },
        },
        AuthService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(AuthService);
    codes = moduleRef.get(AuthCodeRepository);
    authCodes = moduleRef.get(AuthCodeService);
    notifications = moduleRef.get(NotificationService);
    mail = moduleRef.get<LogMailTransport>(MailTransport);
  });

  describe('register', () => {
    it('records current consent, allows absence, and rejects stale consent', async () => {
      const base = {
        fullName: 'Legal Member', contactNumber: '09170000001',
        password: 'SecurePass123!', dcphIdPhotoPath: 'ids/legal.jpg',
      };
      await expect(service.register({ ...base, email: 'old@example.test',
        acceptedTermsVersion: 'old',
      })).rejects.toThrow('Please accept the current terms to register.');
      await expect(service.registerWithInvite('unused', {
        ...base, email: 'alias@example.test', acceptedTermsVersion: 'old',
      })).rejects.toThrow('Please accept the current terms to register.');
      for (const accepted of [true, false]) {
        const email = `legal-${accepted}@example.test`;
        const result = await service.register({ ...base, email,
          ...(accepted ? { acceptedTermsVersion: CURRENT_TERMS_VERSION } : {}),
        });
        expect(result.profile.termsAcceptanceRequired).toBe(!accepted);
        const stored = store.getProfileByEmail(email)!;
        expect(stored.termsVersionAccepted ?? null)
          .toBe(accepted ? CURRENT_TERMS_VERSION : null);
        if (accepted) expect(stored.termsAcceptedAt).toEqual(expect.any(String));
        const login = await service.login({ email, password: base.password });
        expect(login.profile.currentTermsVersion).toBe(CURRENT_TERMS_VERSION);
        expect(login.profile.termsAcceptanceRequired).toBe(!accepted);
      }
    });

    it('creates a pending member profile', async () => {
      const result = await service.register({
        fullName: 'Test User',
        email: 'test@example.com',
        contactNumber: '09170000001',
        password: 'Password123!',
        dcphIdPhotoPath: 'dcph-ids/test-user.jpg',
      });

      expect(result.nextStep).toBe('pending_approval');
      expect(result.accessToken).toBeTruthy();
      expect(result.tokenType).toBe('Bearer');
      expect(result.profile.email).toBe('test@example.com');
      expect(result.profile.registrationStatus).toBe('pending');
      expect(result.profile.role).toBe('member');
    });

    it('throws when email is already registered', async () => {
      await service.register({
        fullName: 'First',
        email: 'dup@example.com',
        contactNumber: '09170000002',
        password: 'Password123!',
        dcphIdPhotoPath: 'dcph-ids/dup-first.jpg',
      });

      await expect(
        service.register({
          fullName: 'Second',
          email: 'dup@example.com',
          contactNumber: '09170000003',
          password: 'Password456!',
          dcphIdPhotoPath: 'dcph-ids/dup-second.jpg',
        }),
      ).rejects.toThrow('Email is already registered');
    });

    it('requires a DCPH ID photo when no invite code is provided', async () => {
      await expect(
        service.register({
          fullName: 'No Verification',
          email: 'no.verification@example.com',
          contactNumber: '09170000009',
          password: 'Password123!',
        }),
      ).rejects.toThrow(
        'Upload your DCPH ID photo or enter a valid invite code to continue',
      );
    });

    it('auto-approves registration when a valid invite code is provided', async () => {
      const admin = store
        .listProfiles()
        .find((profile) => profile.role === 'admin')!;
      const invite = await service.createInvite(admin.id);

      const result = await service.register({
        fullName: 'Invited User',
        email: 'invited@example.com',
        contactNumber: '09170000004',
        password: 'Password123!',
        inviteCode: invite.code,
      });

      expect(result.nextStep).toBe('login');
      expect(result.profile.registrationStatus).toBe('approved');
      expect(result.profile.inviteLinkId).toBe(invite.id);
      expect(store.findInviteByToken(invite.code)?.usedBy).toBe(
        result.profile.id,
      );
      expect(store.findInviteByToken(invite.code)?.usedAt).toBeTruthy();
    });

    it('rejects a used invite code', async () => {
      const admin = store
        .listProfiles()
        .find((profile) => profile.role === 'admin')!;
      const invite = await service.createInvite(admin.id);

      await service.register({
        fullName: 'First Invite User',
        email: 'first.invite@example.com',
        contactNumber: '09170000005',
        password: 'Password123!',
        inviteCode: invite.code,
      });

      await expect(
        service.register({
          fullName: 'Second Invite User',
          email: 'second.invite@example.com',
          contactNumber: '09170000006',
          password: 'Password123!',
          inviteCode: invite.code,
        }),
      ).rejects.toThrow('Invite code has already been used');
    });

    it('rejects an expired invite code', async () => {
      const admin = store
        .listProfiles()
        .find((profile) => profile.role === 'admin')!;
      const expiredInvite = store.createInviteLink({
        createdBy: admin.id,
        token: 'Ab3dE6fGh1',
        expiresAt: new Date(Date.now() - 60_000).toISOString(),
      });

      await expect(
        service.register({
          fullName: 'Expired Invite User',
          email: 'expired.invite@example.com',
          contactNumber: '09170000007',
          password: 'Password123!',
          inviteCode: expiredInvite.token,
        }),
      ).rejects.toThrow('Invite code has expired');
    });
  });

  describe('invite codes', () => {
    it('generates a 10-character mixed-case alphanumeric invite code with a 20-minute expiry', async () => {
      const admin = store
        .listProfiles()
        .find((profile) => profile.role === 'admin')!;

      const start = Date.now();
      const invite = await service.createInvite(admin.id);
      const expiresInMs = new Date(invite.expiresAt).getTime() - start;

      expect(invite.code).toHaveLength(10);
      expect(invite.code).toMatch(/^[A-Za-z0-9]{10}$/);
      expect(invite.code).toMatch(/[A-Z]/);
      expect(invite.code).toMatch(/[a-z]/);
      expect(invite.code).toMatch(/\d/);
      expect(invite.token).toBe(invite.code);
      expect(invite.expiresInMinutes).toBe(20);
      expect(expiresInMs).toBeGreaterThanOrEqual(19 * 60 * 1000);
      expect(expiresInMs).toBeLessThanOrEqual(20 * 60 * 1000 + 5_000);
    });

    it('lists every code newest first with its live status', async () => {
      const admin = store
        .listProfiles()
        .find((profile) => profile.role === 'admin')!;

      const active = await service.createInvite(admin.id);
      const redeemed = await service.createInvite(admin.id);
      const expired = store.createInviteLink({
        createdBy: admin.id,
        token: 'Zz9yX8wV7u',
        expiresAt: new Date(Date.now() - 60_000).toISOString(),
      });

      const registration = await service.register({
        fullName: 'Listed Invite User',
        email: 'listed.invite@example.com',
        contactNumber: '09170000011',
        password: 'Password123!',
        inviteCode: redeemed.code,
      });

      const listed = await service.listInvites();
      const byCode = new Map(listed.map((item) => [item.code, item]));

      expect(listed).toHaveLength(3);
      expect(byCode.get(active.code)?.status).toBe('active');
      expect(byCode.get(expired.token)?.status).toBe('expired');
      expect(byCode.get(redeemed.code)?.status).toBe('used');
      expect(byCode.get(redeemed.code)?.usedAt).toBeTruthy();
      expect(byCode.get(redeemed.code)?.usedBy).toBe(registration.profile.id);
      expect(byCode.get(redeemed.code)?.usedByName).toBe('Listed Invite User');
      expect(byCode.get(active.code)?.createdByName).toBe(admin.fullName);
      expect(byCode.get(active.code)?.usedBy).toBeUndefined();

      const createdAts = listed.map((item) => item.createdAt);
      expect([...createdAts].sort().reverse()).toEqual(createdAts);
    });

    it('reports invite code validation state accurately', async () => {
      const admin = store
        .listProfiles()
        .find((profile) => profile.role === 'admin')!;
      const invite = await service.createInvite(admin.id);
      const validResult = await service.validateInvite(invite.code);

      expect(validResult.valid).toBe(true);
      expect(validResult.reason).toBe('valid');

      await service.register({
        fullName: 'Validated Invite User',
        email: 'validated.invite@example.com',
        contactNumber: '09170000008',
        password: 'Password123!',
        inviteCode: invite.code,
      });

      const usedResult = await service.validateInvite(invite.code);
      const invalidResult = await service.validateInvite('badCODE123');

      expect(usedResult.valid).toBe(false);
      expect(usedResult.reason).toBe('used');
      expect(invalidResult.valid).toBe(false);
      expect(invalidResult.reason).toBe('invalid');
    });
  });

  describe('login', () => {
    it('returns an access token for valid credentials', async () => {
      const member = store
        .listProfiles()
        .find((p) => p.role === 'member' && p.password);

      expect(member).toBeDefined();

      const result = await service.login({
        email: member!.email,
        password: member!.password!,
      });

      expect(result.accessToken).toBeTruthy();
      expect(result.profile.id).toBe(member!.id);
    });

    it('throws for wrong password', async () => {
      const member = store
        .listProfiles()
        .find((p) => p.role === 'member' && p.password);

      await expect(
        service.login({ email: member!.email, password: 'wrongpassword' }),
      ).rejects.toThrow();
    });

    it('throws for unknown email', async () => {
      await expect(
        service.login({
          email: 'nobody@nowhere.com',
          password: 'irrelevant',
        }),
      ).rejects.toThrow();
    });
  });

  describe('forgotPassword', () => {
    it('mails a 6-digit code to a known email', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');

      await service.forgotPassword(member!.email);

      const sent = mail.lastTo(member!.email);
      expect(sent).toBeDefined();
      expect(sent!.subject).toMatch(/password reset code/i);
      expect(sent!.text).toMatch(/\b\d{6}\b/);
    });

    it('leaves the admins alone while mail is working', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const admin = store.listProfiles().find((p) => p.role === 'admin');

      const before = store.listNotifications(admin!.id).length;
      await service.forgotPassword(member!.email);

      // The admin alert is the fallback for when mail cannot be sent, not the
      // primary path it used to be -- raising it on every request would bury
      // the admins in work the member can now do themselves.
      expect(store.listNotifications(admin!.id)).toHaveLength(before);
    });

    it('falls back to an admin alert when the mail cannot be sent', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const admin = store.listProfiles().find((p) => p.role === 'admin');
      jest
        .spyOn(mail, 'send')
        .mockRejectedValueOnce(new Error('provider unreachable'));

      const before = store.listNotifications(admin!.id).length;
      await service.forgotPassword(member!.email);
      const raised = store
        .listNotifications(admin!.id)
        .slice(before)
        .filter(
          (notification) =>
            notification.data?.action === 'password_reset_request',
        );

      expect(raised).toHaveLength(1);
      expect(raised[0].isPersistentAlert).toBe(true);
    });

    it('answers identically for an unknown email and mails nothing', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');

      const known = await service.forgotPassword(member!.email);
      mail.clear();
      const unknown = await service.forgotPassword('ghost@nowhere.com');

      // Same wording either way: the endpoint must not leak whether an
      // account exists.
      expect(unknown.message).toBe(known.message);
      expect(mail.outbox).toHaveLength(0);
    });

    it('treats a deleted profile as an unknown email without codes, mail or admin alerts', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      member.deletedAt = '2030-01-01T00:00:00Z';
      const send = jest
        .spyOn(authCodes, 'issueAndSend')
        .mockResolvedValue(false);
      const notify = jest.spyOn(notifications, 'notify');
      const unknown = await service.forgotPassword('ghost@nowhere.com');
      expect(await service.forgotPassword(member.email)).toEqual(unknown);
      expect(
        await codes.findLatest(member.id, 'password_reset'),
      ).toBeUndefined();
      expect(mail.outbox).toEqual([]);
      expect(send).not.toHaveBeenCalled();
      expect(notify).not.toHaveBeenCalled();
    });

    it('treats a suspended profile as an unknown email without codes, mail or admin alerts', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      member.isActive = false;
      const send = jest
        .spyOn(authCodes, 'issueAndSend')
        .mockResolvedValue(false);
      const notify = jest.spyOn(notifications, 'notify');
      const unknown = await service.forgotPassword('ghost@nowhere.com');
      expect(await service.forgotPassword(member.email)).toEqual(unknown);
      expect(
        await codes.findLatest(member.id, 'password_reset'),
      ).toBeUndefined();
      expect(mail.outbox).toEqual([]);
      expect(send).not.toHaveBeenCalled();
      expect(notify).not.toHaveBeenCalled();
    });

    it('stays quiet about the resend cooldown so it cannot be probed', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');

      const first = await service.forgotPassword(member!.email);
      mail.clear();
      const second = await service.forgotPassword(member!.email);

      // A second request inside the cooldown sends nothing, but says exactly
      // what the first one said: a different answer here would tell an
      // attacker that the address is real.
      expect(second.message).toBe(first.message);
      expect(mail.outbox).toHaveLength(0);
    });
  });

  describe('resetPassword', () => {
    /** Pulls the code out of the mail the member would have received. */
    async function requestCode(email: string): Promise<string> {
      mail.clear();
      await service.forgotPassword(email);
      const body = mail.lastTo(email)!.text;
      return /\b(\d{6})\b/.exec(body)![1];
    }

    it('sets the new password and lets the member log in with it', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const code = await requestCode(member!.email);

      await service.resetPassword({
        email: member!.email,
        code,
        newPassword: 'BrandNewPass1!',
      });

      await expect(
        service.login({ email: member!.email, password: 'BrandNewPass1!' }),
      ).resolves.toMatchObject({ tokenType: 'Bearer' });
    });

    it('revokes tokens issued before the reset', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const before = member!.tokenVersion ?? 0;
      const code = await requestCode(member!.email);

      await service.resetPassword({
        email: member!.email,
        code,
        newPassword: 'BrandNewPass1!',
      });

      expect(store.getProfile(member!.id)!.tokenVersion).toBeGreaterThan(
        before,
      );
    });

    it('marks the email verified, since the code proved the inbox', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const code = await requestCode(member!.email);

      await service.resetPassword({
        email: member!.email,
        code,
        newPassword: 'BrandNewPass1!',
      });

      expect(store.getProfile(member!.id)!.emailVerifiedAt).toBeTruthy();
    });

    it('rejects a wrong code', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const code = await requestCode(member!.email);
      const wrong = code === '000000' ? '111111' : '000000';

      await expect(
        service.resetPassword({
          email: member!.email,
          code: wrong,
          newPassword: 'BrandNewPass1!',
        }),
      ).rejects.toThrow(/incorrect or has expired/i);
    });

    it('refuses to spend the same code twice', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const code = await requestCode(member!.email);

      await service.resetPassword({
        email: member!.email,
        code,
        newPassword: 'BrandNewPass1!',
      });

      await expect(
        service.resetPassword({
          email: member!.email,
          code,
          newPassword: 'AnotherPass1!',
        }),
      ).rejects.toThrow(/incorrect or has expired/i);
    });

    it('kills the code after too many wrong guesses', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const code = await requestCode(member!.email);

      for (let attempt = 0; attempt < 4; attempt += 1) {
        await expect(
          service.resetPassword({
            email: member!.email,
            code: '000000',
            newPassword: 'BrandNewPass1!',
          }),
        ).rejects.toThrow(/incorrect or has expired/i);
      }

      await expect(
        service.resetPassword({
          email: member!.email,
          code: '000000',
          newPassword: 'BrandNewPass1!',
        }),
      ).rejects.toThrow(/too many incorrect codes/i);

      // Even the right code is worthless now: the whole point of the limit is
      // that the attacker's grinding retires the code rather than eventually
      // finding it.
      await expect(
        service.resetPassword({
          email: member!.email,
          code,
          newPassword: 'BrandNewPass1!',
        }),
      ).rejects.toThrow(/incorrect or has expired/i);
    });

    it('treats a deleted profile like an unknown email and issues no auth code or alert', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      member.deletedAt = '2030-01-01T00:00:00Z';
      const before = { ...member };
      const verify = jest.spyOn(authCodes, 'verify');
      const notify = jest.spyOn(notifications, 'notify');
      const input = { code: '000000', newPassword: 'BrandNewPass1!' };
      const unknown = await service
        .resetPassword({ ...input, email: 'ghost@nowhere.com' })
        .catch((error: unknown) => error);
      const deleted = await service
        .resetPassword({ ...input, email: member.email })
        .catch((error: unknown) => error);
      expect(deleted).toMatchObject({
        status: 400,
        message: 'That code is incorrect or has expired. Request a new one.',
      });
      expect(deleted).toMatchObject({ message: (unknown as Error).message });
      expect(
        await codes.findLatest(member.id, 'password_reset'),
      ).toBeUndefined();
      expect(member).toEqual(before);
      expect(verify).not.toHaveBeenCalled();
      expect(notify).not.toHaveBeenCalled();
      expect(mail.outbox).toEqual([]);
    });

    it('does not consume a code issued before the profile was deleted', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      const code = await requestCode(member.email);
      const before = await codes.findLatest(member.id, 'password_reset');
      member.deletedAt = '2030-01-01T00:00:00Z';
      const verify = jest.spyOn(authCodes, 'verify');
      await expect(
        service.resetPassword({
          email: member.email,
          code,
          newPassword: 'BrandNewPass1!',
        }),
      ).rejects.toThrow(
        'That code is incorrect or has expired. Request a new one.',
      );
      expect(await codes.findLatest(member.id, 'password_reset')).toEqual(
        before,
      );
      expect(verify).not.toHaveBeenCalled();
    });

    it('refuses a code issued before the profile was suspended and keeps the password', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      const code = await requestCode(member.email);
      const issued = await codes.findLatest(member.id, 'password_reset');
      member.isActive = false;
      const before = { ...member };
      const verify = jest.spyOn(authCodes, 'verify');
      const notify = jest.spyOn(notifications, 'notify');
      await expect(
        service.resetPassword({
          email: member.email,
          code,
          newPassword: 'BrandNewPass1!',
        }),
      ).rejects.toMatchObject({
        status: 400,
        message: 'That code is incorrect or has expired. Request a new one.',
      });
      expect(store.getProfile(member.id)).toEqual(before);
      expect(store.getProfile(member.id)!.password).toBe(before.password);
      expect(await codes.findLatest(member.id, 'password_reset')).toEqual(
        issued,
      );
      expect(verify).not.toHaveBeenCalled();
      expect(notify).not.toHaveBeenCalled();
    });

    it('lets a reactivated profile reset its password again', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      member.isActive = false;
      await service.forgotPassword(member.email);
      expect(mail.lastTo(member.email)).toBeUndefined();
      member.isActive = true;
      const code = await requestCode(member.email);

      await service.resetPassword({
        email: member.email,
        code,
        newPassword: 'BrandNewPass1!',
      });

      await expect(
        service.login({ email: member.email, password: 'BrandNewPass1!' }),
      ).resolves.toMatchObject({ tokenType: 'Bearer' });
    });

    it('answers an unknown email the same way a wrong code is answered', async () => {
      await expect(
        service.resetPassword({
          email: 'ghost@nowhere.com',
          code: '000000',
          newPassword: 'BrandNewPass1!',
        }),
      ).rejects.toThrow(/incorrect or has expired/i);
    });
  });

  describe('adminResetPassword', () => {
    it('is rejected outside postgres mode', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');

      await expect(
        service.adminResetPassword(member!.id, 'newpassword'),
      ).rejects.toThrow(/postgres/i);
    });
  });
});
