import { SupabaseService } from '../supabase/supabase.service';
import { SupabaseProfileRepository } from './profile.repository.supabase';

describe('SupabaseProfileRepository', () => {
  it('omits dcph_id_photo_path when it is not provided', async () => {
    let capturedPayload: Record<string, unknown> | undefined;

    const single = jest.fn().mockResolvedValue({
      data: {
        id: 'profile-1',
        auth_id: 'auth-1',
        role: 'member',
        full_name: 'New Member',
        contact_number: '09170000001',
        email: 'new.member@example.com',
        registration_status: 'pending',
        rejection_reason: null,
        invite_link_id: null,
        is_active: true,
        created_at: '2026-04-30T00:00:00.000Z',
        updated_at: '2026-04-30T00:00:00.000Z',
      },
      error: null,
    });
    const select = jest.fn().mockReturnValue({ single });
    const insert = jest.fn().mockImplementation((payload) => {
      capturedPayload = payload as Record<string, unknown>;
      return { select };
    });
    const from = jest.fn().mockReturnValue({ insert });

    const repository = new SupabaseProfileRepository({
      client: { from },
    } as unknown as SupabaseService);

    await repository.create({
      authId: 'auth-1',
      role: 'member',
      fullName: 'New Member',
      contactNumber: '09170000001',
      email: 'new.member@example.com',
      registrationStatus: 'pending',
      isActive: true,
    });

    expect(capturedPayload).toBeDefined();
    expect(capturedPayload).not.toHaveProperty('dcph_id_photo_path');
    expect(select).toHaveBeenCalledWith('*');
    expect(single).toHaveBeenCalled();
  });

  it('surfaces a targeted patch message when the live DB is missing dcph_id_photo_path', async () => {
    const single = jest.fn().mockResolvedValue({
      data: null,
      error: {
        message:
          "Could not find the 'dcph_id_photo_path' column of 'profiles' in the schema cache",
      },
    });
    const select = jest.fn().mockReturnValue({ single });
    const insert = jest.fn().mockReturnValue({ select });
    const from = jest.fn().mockReturnValue({ insert });

    const repository = new SupabaseProfileRepository({
      client: { from },
    } as unknown as SupabaseService);

    await expect(
      repository.create({
        authId: 'auth-2',
        role: 'member',
        fullName: 'Photo Member',
        contactNumber: '09170000002',
        email: 'photo.member@example.com',
        registrationStatus: 'pending',
        dcphIdPhotoPath: 'dcph-ids/photo-member.jpg',
        isActive: true,
      }),
    ).rejects.toThrow(
      'Apply backend/supabase/patches/2026-05-08-profile-dcph-id-photo-path.sql and restart the backend.',
    );
  });
});
