import { SupabaseService } from '../supabase/supabase.service';
import { SupabaseRatingRepository } from './rating.repository.supabase';

describe('SupabaseRatingRepository', () => {
  it('surfaces a targeted patch message when the live DB is missing ratings', async () => {
    const returns = jest.fn().mockResolvedValue({
      data: null,
      error: {
        message:
          "Could not find the table 'public.ratings' in the schema cache",
      },
    });
    const order = jest.fn().mockReturnValue({ returns });
    const eq = jest.fn().mockReturnValue({ order });
    const select = jest.fn().mockReturnValue({ eq });
    const from = jest.fn().mockReturnValue({ select });

    const repository = new SupabaseRatingRepository({
      client: { from },
    } as unknown as SupabaseService);

    await expect(repository.listForRider('rider-1')).rejects.toThrow(
      'Apply backend/supabase/patches/2026-06-20-ratings.sql and reload the Supabase schema cache.',
    );
    expect(from).toHaveBeenCalledWith('ratings');
  });
});
