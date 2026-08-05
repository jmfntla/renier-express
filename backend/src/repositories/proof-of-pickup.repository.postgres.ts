import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { ProofOfPickup } from '../store/types';
import {
  CreateProofOfPickupInput,
  ProofOfPickupRepository,
} from './proof-of-pickup.repository';

interface ProofOfPickupRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  stop_id: string;
  rider_id: string;
  photo_path: string;
  remarks: string | null;
  captured_at: string;
  latitude: number | null;
  longitude: number | null;
  created_at: string;
}

function rowToPickupProof(row: ProofOfPickupRow): ProofOfPickup {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    stopId: row.stop_id,
    riderId: row.rider_id,
    photoPath: row.photo_path,
    remarks: row.remarks ?? undefined,
    capturedAt: row.captured_at,
    latitude: row.latitude ?? undefined,
    longitude: row.longitude ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresProofOfPickupRepository extends ProofOfPickupRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async getForOrder(orderId: string): Promise<ProofOfPickup | undefined> {
    const { rows } = await this.pg.query<ProofOfPickupRow>(
      'SELECT * FROM proof_of_pickup WHERE order_id = $1',
      [orderId],
    );
    return rows[0] ? rowToPickupProof(rows[0]) : undefined;
  }

  async create(input: CreateProofOfPickupInput): Promise<ProofOfPickup> {
    const { rows } = await this.pg.query<ProofOfPickupRow>(
      `INSERT INTO proof_of_pickup
         (order_id, stop_id, rider_id, test_run_id, photo_path, remarks,
          captured_at, latitude, longitude)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING *`,
      [
        input.orderId,
        input.stopId,
        input.riderId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.photoPath,
        input.remarks ?? null,
        input.capturedAt,
        input.latitude ?? null,
        input.longitude ?? null,
      ],
    );
    return rowToPickupProof(rows[0]);
  }
}
