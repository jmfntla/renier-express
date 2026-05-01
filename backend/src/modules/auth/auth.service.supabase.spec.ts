import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { SupabaseService } from '../../supabase/supabase.service';
import { NotificationService } from '../notification/notification.service';
import { AuthService } from './auth.service';

describe('AuthService (Supabase mode)', () => {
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
        password: 'password123',
      }),
    ).rejects.toThrow('create profile failed');

    expect(createUser).toHaveBeenCalledWith({
      email: 'new.member@example.com',
      password: 'password123',
      email_confirm: true,
    });
    expect(deleteUser).toHaveBeenCalledWith('auth-1');
  });
});
