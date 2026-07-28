import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { RiderLocation } from '../store/types';
import {
  CreateRiderLocationInput,
  RiderLocationRepository,
} from './rider-location.repository';

interface RiderLocationRow {
  id: string;
  test_run_id: string | null;
  rider_id: string;
  latitude: number;
  longitude: number;
  accuracy: number | null;
  heading: number | null;
  speed: number | null;
  recorded_at: string;
  created_at: string;
}

function rowToLocation(row: RiderLocationRow): RiderLocation {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    riderId: row.rider_id,
    latitude: row.latitude,
    longitude: row.longitude,
    accuracy: row.accuracy ?? undefined,
    heading: row.heading ?? undefined,
    speed: row.speed ?? undefined,
    recordedAt: row.recorded_at,
    createdAt: row.created_at,
  };
}

@Injectable()
export class SupabaseRiderLocationRepository extends RiderLocationRepository {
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

  async create(input: CreateRiderLocationInput): Promise<RiderLocation> {
    const { data, error } = await this.client
      .from('rider_locations')
      .insert({
        rider_id: input.riderId,
        test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
        latitude: input.latitude,
        longitude: input.longitude,
        accuracy: input.accuracy ?? null,
        heading: input.heading ?? null,
        speed: input.speed ?? null,
        recorded_at: input.recordedAt,
      })
      .select('*')
      .single<RiderLocationRow>();

    if (error || !data) {
      throw new InternalServerErrorException(
        `create rider location: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToLocation(data);
  }

  async getLatest(riderId: string): Promise<RiderLocation | undefined> {
    const { data, error } = await this.client
      .from('rider_locations')
      .select('*')
      .eq('rider_id', riderId)
      .order('recorded_at', { ascending: false })
      .limit(1)
      .maybeSingle<RiderLocationRow>();

    if (error) {
      throw new InternalServerErrorException(
        `get latest rider location: ${error.message}`,
      );
    }
    return data ? rowToLocation(data) : undefined;
  }

  async listForRider(riderId: string): Promise<RiderLocation[]> {
    const { data, error } = await this.client
      .from('rider_locations')
      .select('*')
      .eq('rider_id', riderId)
      .order('recorded_at', { ascending: false })
      .returns<RiderLocationRow[]>();

    if (error) {
      throw new InternalServerErrorException(
        `list rider locations: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToLocation);
  }

  async pruneOlderThan(cutoffIso: string): Promise<number> {
    const { data, error } = await this.client
      .from('rider_locations')
      .select('id, rider_id')
      .lt('recorded_at', cutoffIso)
      .returns<{ id: string; rider_id: string }[]>();

    if (error) {
      throw new InternalServerErrorException(
        `prune rider locations (select): ${error.message}`,
      );
    }
    const rows = data ?? [];
    if (rows.length === 0) {
      return 0;
    }

    // Keep each rider's most recent fix so last-known-position lookups
    // (intra-day proximity, live view fallback) keep working.
    const keepIds = new Set<string>();
    for (const riderId of new Set(rows.map((row) => row.rider_id))) {
      const { data: latest, error: latestError } = await this.client
        .from('rider_locations')
        .select('id')
        .eq('rider_id', riderId)
        .order('recorded_at', { ascending: false })
        .limit(1)
        .maybeSingle<{ id: string }>();
      if (latestError) {
        throw new InternalServerErrorException(
          `prune rider locations (latest): ${latestError.message}`,
        );
      }
      if (latest) {
        keepIds.add(latest.id);
      }
    }

    const deleteIds = rows
      .map((row) => row.id)
      .filter((id) => !keepIds.has(id));
    const chunkSize = 500;
    for (let index = 0; index < deleteIds.length; index += chunkSize) {
      const chunk = deleteIds.slice(index, index + chunkSize);
      const { error: deleteError } = await this.client
        .from('rider_locations')
        .delete()
        .in('id', chunk);
      if (deleteError) {
        throw new InternalServerErrorException(
          `prune rider locations (delete): ${deleteError.message}`,
        );
      }
    }
    return deleteIds.length;
  }
}
