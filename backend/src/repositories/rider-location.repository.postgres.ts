import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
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
export class PostgresRiderLocationRepository extends RiderLocationRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async create(input: CreateRiderLocationInput): Promise<RiderLocation> {
    const { rows } = await this.pg.query<RiderLocationRow>(
      `INSERT INTO rider_locations
         (rider_id, test_run_id, latitude, longitude, accuracy, heading, speed, recorded_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING *`,
      [
        input.riderId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.latitude,
        input.longitude,
        input.accuracy ?? null,
        input.heading ?? null,
        input.speed ?? null,
        input.recordedAt,
      ],
    );
    return rowToLocation(rows[0]);
  }

  async getLatest(riderId: string): Promise<RiderLocation | undefined> {
    const { rows } = await this.pg.query<RiderLocationRow>(
      'SELECT * FROM rider_locations WHERE rider_id = $1 ORDER BY recorded_at DESC LIMIT 1',
      [riderId],
    );
    return rows[0] ? rowToLocation(rows[0]) : undefined;
  }

  async listForRider(riderId: string): Promise<RiderLocation[]> {
    const { rows } = await this.pg.query<RiderLocationRow>(
      'SELECT * FROM rider_locations WHERE rider_id = $1 ORDER BY recorded_at DESC',
      [riderId],
    );
    return rows.map(rowToLocation);
  }

  async pruneOlderThan(cutoffIso: string): Promise<number> {
    // Delete rows older than the cutoff, but always keep each rider's most
    // recent fix (last-known-position lookups depend on it).
    const { rowCount } = await this.pg.query(
      `DELETE FROM rider_locations
       WHERE recorded_at < $1
         AND id NOT IN (
           SELECT DISTINCT ON (rider_id) id
           FROM rider_locations
           ORDER BY rider_id, recorded_at DESC
         )`,
      [cutoffIso],
    );
    return rowCount ?? 0;
  }
}
