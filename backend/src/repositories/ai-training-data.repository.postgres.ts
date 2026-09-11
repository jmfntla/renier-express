import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { toDateKey } from '../postgres/pg-helpers';
import { AiTrainingData } from '../store/types';
import {
  AiTrainingDataRepository,
  CreateAiTrainingDataInput,
} from './ai-training-data.repository';

interface AiTrainingDataRow {
  id: string;
  test_run_id: string | null;
  order_id: string | null;
  distance_km: number | null;
  day_of_week: number | null;
  hour_of_day: number | null;
  area_cluster: number | null;
  batch_size: number | null;
  stop_sequence_position: number | null;
  actual_delivery_duration_minutes: number | null;
  booking_date: string | Date | null;
  booking_count_for_date: number | null;
  created_at: string;
}

function rowToData(row: AiTrainingDataRow): AiTrainingData {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id ?? '',
    bookingDate: row.booking_date ? toDateKey(row.booking_date) : '',
    bookingCountForDate: row.booking_count_for_date ?? 0,
    distanceKm: row.distance_km ?? undefined,
    dayOfWeek: row.day_of_week ?? undefined,
    hourOfDay: row.hour_of_day ?? undefined,
    areaCluster: row.area_cluster ?? undefined,
    batchSize: row.batch_size ?? undefined,
    stopSequencePosition: row.stop_sequence_position ?? undefined,
    actualDeliveryDurationMinutes:
      row.actual_delivery_duration_minutes ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresAiTrainingDataRepository extends AiTrainingDataRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async list(): Promise<AiTrainingData[]> {
    const { rows } = await this.pg.query<AiTrainingDataRow>(
      'SELECT * FROM ai_training_data ORDER BY created_at DESC',
    );
    return rows.map(rowToData);
  }

  async count(): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      'SELECT count(*)::int AS count FROM ai_training_data',
    );
    return rows[0]?.count ?? 0;
  }

  async countDistinctBookingDates(): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      `SELECT count(DISTINCT booking_date)::int AS count
         FROM ai_training_data
        WHERE booking_date IS NOT NULL`,
    );
    return rows[0]?.count ?? 0;
  }

  /**
   * Prefix match written as `left(order_id, n) = prefix` rather than a LIKE,
   * so the caller's prefix needs no `%`/`_` escaping.
   */
  async deleteByOrderIdPrefix(prefix: string): Promise<number> {
    const { rowCount } = await this.pg.query(
      'DELETE FROM ai_training_data WHERE left(order_id, $2) = $1',
      [prefix, prefix.length],
    );
    return rowCount ?? 0;
  }

  /**
   * Multi-row INSERT. The bundled dataset is ~6.9k rows, and seeding it one
   * statement at a time made a cold boot against a hosted database take
   * minutes; a chunked VALUES list turns that into a handful of round-trips.
   */
  async createMany(
    inputs: CreateAiTrainingDataInput[],
  ): Promise<AiTrainingData[]> {
    if (!inputs.length) {
      return [];
    }
    const testRunId = getCurrentTestRunId() ?? null;
    const values: unknown[] = [];
    const tuples = inputs.map((input, i) => {
      const base = i * 11;
      values.push(
        input.orderId,
        input.testRunId ?? testRunId,
        input.distanceKm ?? null,
        input.dayOfWeek ?? null,
        input.hourOfDay ?? null,
        input.areaCluster ?? null,
        input.batchSize ?? null,
        input.stopSequencePosition ?? null,
        input.actualDeliveryDurationMinutes ?? null,
        input.bookingDate || null,
        input.bookingCountForDate,
      );
      return `($${base + 1},$${base + 2},$${base + 3},$${base + 4},$${base + 5},$${base + 6},$${base + 7},$${base + 8},$${base + 9},$${base + 10},$${base + 11})`;
    });

    const { rows } = await this.pg.query<AiTrainingDataRow>(
      `INSERT INTO ai_training_data
         (order_id, test_run_id, distance_km, day_of_week, hour_of_day, area_cluster,
          batch_size, stop_sequence_position, actual_delivery_duration_minutes,
          booking_date, booking_count_for_date)
       VALUES ${tuples.join(',')} RETURNING *`,
      values,
    );
    return rows.map(rowToData);
  }

  async create(input: CreateAiTrainingDataInput): Promise<AiTrainingData> {
    const { rows } = await this.pg.query<AiTrainingDataRow>(
      `INSERT INTO ai_training_data
         (order_id, test_run_id, distance_km, day_of_week, hour_of_day, area_cluster,
          batch_size, stop_sequence_position, actual_delivery_duration_minutes,
          booking_date, booking_count_for_date)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) RETURNING *`,
      [
        input.orderId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.distanceKm ?? null,
        input.dayOfWeek ?? null,
        input.hourOfDay ?? null,
        input.areaCluster ?? null,
        input.batchSize ?? null,
        input.stopSequencePosition ?? null,
        input.actualDeliveryDurationMinutes ?? null,
        input.bookingDate || null,
        input.bookingCountForDate,
      ],
    );
    return rowToData(rows[0]);
  }
}
