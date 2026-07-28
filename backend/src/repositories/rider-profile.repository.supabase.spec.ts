import { SupabaseService } from '../supabase/supabase.service';
import { SupabaseRiderProfileRepository } from './rider-profile.repository.supabase';

describe('SupabaseRiderProfileRepository', () => {
  it('surfaces a targeted patch message when availability_updated_at is missing', async () => {
    const maybeSingle = jest.fn().mockResolvedValue({
      data: null,
      error: {
        message:
          "Could not find the 'availability_updated_at' column of 'rider_profiles' in the schema cache",
      },
    });
    const select = jest.fn().mockReturnValue({ maybeSingle });
    const eq = jest.fn().mockReturnValue({ select });
    const update = jest.fn().mockReturnValue({ eq });
    const from = jest.fn().mockReturnValue({ update });

    const repository = new SupabaseRiderProfileRepository({
      client: { from },
    } as unknown as SupabaseService);

    await expect(
      repository.updateAvailability('rider-1', false),
    ).rejects.toThrow(
      'Apply backend/supabase/patches/2026-06-09-rider-availability-updated-at.sql and reload the Supabase schema cache.',
    );
    expect(from).toHaveBeenCalledWith('rider_profiles');
  });
});
