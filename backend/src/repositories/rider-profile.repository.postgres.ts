import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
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
    coverageZone = Object.values(
      row.coverage_zone as Record<string, unknown>,
    ).filter((value): value is string => typeof value === 'string');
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

@Injectable()
export class PostgresRiderProfileRepository extends RiderProfileRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async list(): Promise<RiderProfile[]> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      'SELECT * FROM rider_profiles ORDER BY created_at ASC',
    );
    return rows.map(rowToRider);
  }

  async getById(id: string): Promise<RiderProfile | undefined> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      'SELECT * FROM rider_profiles WHERE id = $1',
      [id],
    );
    return rows[0] ? rowToRider(rows[0]) : undefined;
  }

  async getByProfileId(profileId: string): Promise<RiderProfile | undefined> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      'SELECT * FROM rider_profiles WHERE profile_id = $1',
      [profileId],
    );
    return rows[0] ? rowToRider(rows[0]) : undefined;
  }

  async updateAvailability(
    id: string,
    isAvailable: boolean,
  ): Promise<RiderProfile | undefined> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      `UPDATE rider_profiles
       SET is_available = $1, availability_updated_at = now(), updated_at = now()
       WHERE id = $2 RETURNING *`,
      [isAvailable, id],
    );
    return rows[0] ? rowToRider(rows[0]) : undefined;
  }
}
