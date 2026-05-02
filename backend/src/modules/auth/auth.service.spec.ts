import { Test } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryNotificationRepositoryProvider,
  inMemoryProfileRepositoryProvider,
} from '../../repositories/testing';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { InMemoryInviteLinkRepository } from '../../repositories/invite-link.repository.memory';
import { SupabaseService } from '../../supabase/supabase.service';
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
        {
          provide: SupabaseService,
          useValue: { adminClient: undefined, authClient: undefined },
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
        password: 'password123',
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
        password: 'password123',
      });

      await expect(
        service.register({
          fullName: 'Second',
          email: 'dup@example.com',
          contactNumber: '09170000003',
          password: 'password456',
        }),
      ).rejects.toThrow('Email is already registered');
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
    it('completes silently for a known email (memory mode, no email sent)', async () => {
      const member = store.listProfiles().find((p) => p.role === 'member');

      await expect(
        service.forgotPassword(member!.email),
      ).resolves.toBeUndefined();
    });

    it('completes silently for an unknown email without revealing existence', async () => {
      await expect(
        service.forgotPassword('ghost@nowhere.com'),
      ).resolves.toBeUndefined();
    });
  });
});
