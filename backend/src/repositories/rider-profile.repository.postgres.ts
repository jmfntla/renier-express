import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { RiderProfile } from '../store/types';
import {
  CreateRiderProfileInput,
  RiderProfileRepository,
} from './rider-profile.repository';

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
  async anonymize(profileId: string): Promise<void> {
    await this.pg.query(
      'UPDATE rider_profiles SET vehicle_plate=NULL, availability_updated_at=NULL, is_available=false, updated_at=now() WHERE profile_id=$1',
      [profileId],
    );
  }

  constructor(private readonly pg: PgService) {
    super();
  }

  async updateVehiclePlate(
    id: string,
    vehiclePlate: string,
  ): Promise<RiderProfile | undefined> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      'UPDATE rider_profiles SET vehicle_plate = $1, updated_at = now() WHERE id = $2 RETURNING *',
      [vehiclePlate, id],
    );
    return rows[0] ? rowToRider(rows[0]) : undefined;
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

  async create(input: CreateRiderProfileInput): Promise<RiderProfile> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      `INSERT INTO rider_profiles
         (profile_id, coverage_zone, is_available, vehicle_plate)
       VALUES ($1, $2::jsonb, $3, $4)
       ON CONFLICT (profile_id) DO UPDATE
         SET coverage_zone = EXCLUDED.coverage_zone,
             is_available = EXCLUDED.is_available,
             vehicle_plate = EXCLUDED.vehicle_plate,
             updated_at = now()
       RETURNING *`,
      [
        input.profileId,
        JSON.stringify(input.coverageZone),
        input.isAvailable ?? true,
        input.vehiclePlate ?? null,
      ],
    );
    return rowToRider(rows[0]);
  }

  async updateCoverageZone(
    id: string,
    coverageZone: string[],
  ): Promise<RiderProfile | undefined> {
    const { rows } = await this.pg.query<RiderProfileRow>(
      `UPDATE rider_profiles
       SET coverage_zone = $1::jsonb, updated_at = now()
       WHERE id = $2 RETURNING *`,
      [JSON.stringify(coverageZone), id],
    );
    return rows[0] ? rowToRider(rows[0]) : undefined;
  }
}
