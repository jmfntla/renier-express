import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { SupabaseService } from '../../supabase/supabase.service';
import { NotificationService } from '../notification/notification.service';
import { AuthService } from './auth.service';

describe('AuthService (Supabase mode)', () => {
  it('returns auth tokens for a newly registered member', async () => {
    const createUser = jest.fn().mockResolvedValue({
      data: { user: { id: 'auth-2' } },
      error: null,
    });
    const signInWithPassword = jest.fn().mockResolvedValue({
      data: {
        session: {
          access_token: 'access-token',
          refresh_token: 'refresh-token',
          expires_at: 123456,
        },
        user: { id: 'auth-2' },
      },
      error: null,
    });

    const createdProfile = {
      id: 'profile-1',
      authId: 'auth-2',
      role: 'member',
      fullName: 'New Member',
      contactNumber: '09170000001',
      email: 'new.member@example.com',
      registrationStatus: 'pending',
      isActive: true,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };

    const profiles = {
      getByEmail: jest.fn().mockResolvedValue(undefined),
      create: jest.fn().mockResolvedValue(createdProfile),
      list: jest.fn().mockResolvedValue([]),
    } as unknown as ProfileRepository;

    const service = new AuthService(
      {} as AppStore,
      profiles,
      {} as InviteLinkRepository,
      {
        adminClient: {
          auth: {
            admin: {
              createUser,
              deleteUser: jest.fn(),
            },
          },
        },
        authClient: {
          auth: {
            signInWithPassword,
          },
        },
      } as unknown as SupabaseService,
      {
        get: (key: string) => {
          if (key === 'USE_IN_MEMORY_STORE') {
            return 'false';
          }
          return undefined;
        },
      } as ConfigService,
      { notify: jest.fn() } as unknown as NotificationService,
    );

    const result = await service.register({
      fullName: 'New Member',
      email: 'new.member@example.com',
      contactNumber: '09170000001',
      password: 'Password123!',
      dcphIdPhotoPath: 'dcph-ids/new-member.jpg',
    });

    expect(result.nextStep).toBe('pending_approval');
    expect(result.accessToken).toBe('access-token');
    expect(result.refreshToken).toBe('refresh-token');
    expect(result.expiresAt).toBe(123456);
    expect(result.profile).toBe(createdProfile);
    expect(signInWithPassword).toHaveBeenCalledWith({
      email: 'new.member@example.com',
      password: 'Password123!',
    });
  });

  it('rolls back the auth user when profile creation fails', async () => {
    const createUser = jest.fn().mockResolvedValue({
      data: { user: { id: 'auth-1' } },
      error: null,
    });
    const deleteUser = jest.fn().mockResolvedValue({
      data: { user: null },
      error: null,
    });

    const profiles = {
      getByEmail: jest.fn().mockResolvedValue(undefined),
      create: jest.fn().mockRejectedValue(new Error('create profile failed')),
      list: jest.fn(),
    } as unknown as ProfileRepository;

    const service = new AuthService(
      {} as AppStore,
      profiles,
      {} as InviteLinkRepository,
      {
        adminClient: {
          auth: {
            admin: {
              createUser,
              deleteUser,
            },
          },
        },
      } as unknown as SupabaseService,
      {
        get: (key: string) => {
          if (key === 'USE_IN_MEMORY_STORE') {
            return 'false';
          }
          return undefined;
        },
      } as ConfigService,
      { notify: jest.fn() } as unknown as NotificationService,
    );

    await expect(
      service.register({
        fullName: 'New Member',
        email: 'new.member@example.com',
        contactNumber: '09170000001',
        password: 'Password123!',
        dcphIdPhotoPath: 'dcph-ids/new-member.jpg',
      }),
    ).rejects.toThrow('create profile failed');

    expect(createUser).toHaveBeenCalledWith({
      email: 'new.member@example.com',
      password: 'Password123!',
      email_confirm: true,
    });
    expect(deleteUser).toHaveBeenCalledWith('auth-1');
  });
});
