import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryNotificationRepositoryProvider,
  inMemoryProfileRepositoryProvider,
} from '../../repositories/testing';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { InMemoryInviteLinkRepository } from '../../repositories/invite-link.repository.memory';
import { AuthService } from './auth.service';

const inMemoryInviteLinkRepositoryProvider = {
  provide: InviteLinkRepository,
  useClass: InMemoryInviteLinkRepository,
};

describe('AuthService', () => {
  let store: AppStore;
  let service: AuthService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryProfileRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryInviteLinkRepositoryProvider,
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
  });

  describe('register', () => {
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
        password: member!.password,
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
    it('raises an admin alert for a known email', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const admin = store.listProfiles().find((p) => p.role === 'admin');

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

    it('answers identically for an unknown email and raises nothing', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');
      const admin = store.listProfiles().find((p) => p.role === 'admin');

      const known = await service.forgotPassword(member!.email);
      const before = store.listNotifications(admin!.id).length;
      const unknown = await service.forgotPassword('ghost@nowhere.com');

      // Same wording either way: the endpoint must not leak whether an
      // account exists.
      expect(unknown.message).toBe(known.message);
      expect(store.listNotifications(admin!.id)).toHaveLength(before);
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
