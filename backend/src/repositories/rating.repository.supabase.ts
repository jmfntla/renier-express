import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { Rating } from '../store/types';
import { CreateRatingInput, RatingRepository } from './rating.repository';

interface RatingRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  rider_id: string;
  by_profile_id: string;
  stars: number;
  comment: string | null;
  created_at: string;
}

function rowToRating(row: RatingRow): Rating {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    riderId: row.rider_id,
    byProfileId: row.by_profile_id,
    stars: row.stars,
    comment: row.comment ?? undefined,
    createdAt: row.created_at,
  };
}

function isMissingRatingsTableError(error: { message: string }) {
  return (
    error.message.includes("'public.ratings'") ||
    error.message.includes('"public.ratings"') ||
    error.message.includes("Could not find the table 'ratings'") ||
    error.message.includes('Could not find the table "ratings"')
  );
}

function missingRatingsTablePatchMessage() {
  return (
    'Delivery ratings require the live database ratings schema patch. ' +
    'Apply backend/supabase/patches/2026-06-20-ratings.sql and reload the Supabase schema cache.'
  );
}

@Injectable()
export class SupabaseRatingRepository extends RatingRepository {
  constructor(private readonly supabase: SupabaseService) {
    super();
    if (!supabase.client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }
  }

  private get client(): SupabaseClient {
    return this.supabase.client!;
  }

  async getForOrder(orderId: string): Promise<Rating | undefined> {
    const { data, error } = await this.client
      .from('ratings')
      .select('*')
      .eq('order_id', orderId)
      .maybeSingle<RatingRow>();
    if (error) {
      if (isMissingRatingsTableError(error)) {
        throw new InternalServerErrorException(
          missingRatingsTablePatchMessage(),
        );
      }
      throw new InternalServerErrorException(`get rating: ${error.message}`);
    }
    return data ? rowToRating(data) : undefined;
  }

  async listForRider(riderId: string): Promise<Rating[]> {
    const { data, error } = await this.client
      .from('ratings')
      .select('*')
      .eq('rider_id', riderId)
      .order('created_at', { ascending: false })
      .returns<RatingRow[]>();
    if (error) {
      if (isMissingRatingsTableError(error)) {
        throw new InternalServerErrorException(
          missingRatingsTablePatchMessage(),
        );
      }
      throw new InternalServerErrorException(`list ratings: ${error.message}`);
    }
    return (data ?? []).map(rowToRating);
  }

  async create(input: CreateRatingInput): Promise<Rating> {
    const { data, error } = await this.client
      .from('ratings')
      .insert({
        test_run_id: input.testRunId ?? null,
        order_id: input.orderId,
        rider_id: input.riderId,
        by_profile_id: input.byProfileId,
        stars: input.stars,
        comment: input.comment ?? null,
      })
      .select('*')
      .single<RatingRow>();
    if (error || !data) {
      if (error && isMissingRatingsTableError(error)) {
        throw new InternalServerErrorException(
          missingRatingsTablePatchMessage(),
        );
      }
      throw new InternalServerErrorException(
        `create rating: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToRating(data);
  }
}
