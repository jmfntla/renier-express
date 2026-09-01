import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { PaymentStatus, ProofOfDelivery } from '../store/types';
import {
  CreateProofOfDeliveryInput,
  ProofOfDeliveryRepository,
} from './proof-of-delivery.repository';

interface ProofOfDeliveryRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  stop_id: string;
  rider_id: string;
  photo_path: string;
  signature_path: string;
  remarks: string | null;
  payment_status: PaymentStatus;
  amount_collected: number | null;
  collection_shortfall_reason: string | null;
  captured_at: string;
  latitude: number | null;
  longitude: number | null;
  created_at: string;
}

function rowToPod(row: ProofOfDeliveryRow): ProofOfDelivery {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    stopId: row.stop_id,
    riderId: row.rider_id,
    photoPath: row.photo_path,
    signaturePath: row.signature_path,
    remarks: row.remarks ?? undefined,
    paymentStatus: row.payment_status,
    amountCollected: row.amount_collected ?? undefined,
    collectionShortfallReason: row.collection_shortfall_reason ?? undefined,
    capturedAt: row.captured_at,
    latitude: row.latitude ?? undefined,
    longitude: row.longitude ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresProofOfDeliveryRepository extends ProofOfDeliveryRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async getForOrder(orderId: string): Promise<ProofOfDelivery | undefined> {
    const { rows } = await this.pg.query<ProofOfDeliveryRow>(
      'SELECT * FROM proof_of_delivery WHERE order_id = $1',
      [orderId],
    );
    return rows[0] ? rowToPod(rows[0]) : undefined;
  }

  async collectedTotalsByRider(): Promise<Record<string, number>> {
    const { rows } = await this.pg.query<{ rider_id: string; total: number }>(
      `SELECT rider_id, COALESCE(SUM(amount_collected), 0)::numeric AS total
       FROM proof_of_delivery
       WHERE payment_status = 'paid' AND amount_collected IS NOT NULL
       GROUP BY rider_id`,
    );
    return Object.fromEntries(rows.map((row) => [row.rider_id, row.total]));
  }

  async listShortfalls(): Promise<ProofOfDelivery[]> {
    const { rows } = await this.pg.query<ProofOfDeliveryRow>(
      `SELECT pod.* FROM proof_of_delivery pod
       JOIN orders o ON o.id = pod.order_id
       WHERE pod.amount_collected IS NOT NULL
         AND o.total_collection_amount IS NOT NULL
         AND pod.amount_collected < o.total_collection_amount
       ORDER BY pod.captured_at DESC`,
    );
    return rows.map(rowToPod);
  }

  async create(input: CreateProofOfDeliveryInput): Promise<ProofOfDelivery> {
    const { rows } = await this.pg.query<ProofOfDeliveryRow>(
      `INSERT INTO proof_of_delivery
         (order_id, stop_id, rider_id, test_run_id, photo_path, signature_path,
          remarks, payment_status, amount_collected, collection_shortfall_reason,
          captured_at, latitude, longitude)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13) RETURNING *`,
      [
        input.orderId,
        input.stopId,
        input.riderId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.photoPath,
        input.signaturePath,
        input.remarks ?? null,
        input.paymentStatus,
        input.amountCollected ?? null,
        input.collectionShortfallReason ?? null,
        input.capturedAt,
        input.latitude ?? null,
        input.longitude ?? null,
      ],
    );
    return rowToPod(rows[0]);
  }
}
