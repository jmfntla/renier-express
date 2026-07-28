import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { RiderProfile } from '../store/types';
import { RiderProfileRepository } from './rider-profile.repository';

interface RiderProfileRow {
  id: string;
  profile_id: string;
  coverage_zone: unknown;
  is_available: boolean;
  availability_updated_at: string | null;
  vehicle_plate: string | null;
  created_at: string;
  updated_at: string;
}

function rowToRider(row: RiderProfileRow): RiderProfile {
  let coverageZone: string[] = [];
  if (Array.isArray(row.coverage_zone)) {
    coverageZone = row.coverage_zone as string[];
  } else if (row.coverage_zone && typeof row.coverage_zone === 'object') {
    const values = Object.values(row.coverage_zone as Record<string, unknown>);
    coverageZone = values.filter(
      (value): value is string => typeof value === 'string',
    );
  }
  return {
    id: row.id,
    profileId: row.profile_id,
    coverageZone,
    isAvailable: row.is_available,
    availabilityUpdatedAt: row.availability_updated_at ?? undefined,
    vehiclePlate: row.vehicle_plate ?? undefined,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function isMissingAvailabilityUpdatedAtError(error: { message: string }) {
  return (
    error.message.includes("'availability_updated_at' column") ||
    error.message.includes('"availability_updated_at" column') ||
    error.message.includes(
      "Could not find the 'availability_updated_at' column",
    ) ||
    error.message.includes(
      'Could not find the "availability_updated_at" column',
    )
  );
}

function missingAvailabilityUpdatedAtPatchMessage() {
  return (
    'Rider availability timestamps require the live database rider availability patch. ' +
    'Apply backend/supabase/patches/2026-06-09-rider-availability-updated-at.sql and reload the Supabase schema cache.'
  );
}

@Injectable()
export class SupabaseRiderProfileRepository extends RiderProfileRepository {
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

  async list(): Promise<RiderProfile[]> {
    const { data, error } = await this.client
      .from('rider_profiles')
      .select('*')
      .returns<RiderProfileRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list rider profiles: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToRider);
  }

  async getById(id: string): Promise<RiderProfile | undefined> {
    const { data, error } = await this.client
      .from('rider_profiles')
      .select('*')
      .eq('id', id)
      .maybeSingle<RiderProfileRow>();
    if (error) {
      throw new InternalServerErrorException(
        `get rider profile: ${error.message}`,
      );
    }
    return data ? rowToRider(data) : undefined;
  }

  async getByProfileId(profileId: string): Promise<RiderProfile | undefined> {
    const { data, error } = await this.client
      .from('rider_profiles')
      .select('*')
      .eq('profile_id', profileId)
      .maybeSingle<RiderProfileRow>();
    if (error) {
      throw new InternalServerErrorException(
        `get rider by profile id: ${error.message}`,
      );
    }
    return data ? rowToRider(data) : undefined;
  }

  async updateAvailability(
    id: string,
    isAvailable: boolean,
  ): Promise<RiderProfile | undefined> {
    const now = new Date().toISOString();
    const { data, error } = await this.client
      .from('rider_profiles')
      .update({
        is_available: isAvailable,
        availability_updated_at: now,
        updated_at: now,
      })
      .eq('id', id)
      .select('*')
      .maybeSingle<RiderProfileRow>();
    if (error) {
      if (isMissingAvailabilityUpdatedAtError(error)) {
        throw new InternalServerErrorException(
          missingAvailabilityUpdatedAtPatchMessage(),
        );
      }
      throw new InternalServerErrorException(
        `update rider availability: ${error.message}`,
      );
    }
    return data ? rowToRider(data) : undefined;
  }
}
