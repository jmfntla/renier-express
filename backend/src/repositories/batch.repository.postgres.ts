import { Injectable, NotFoundException } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { buildSet, toDateKey } from '../postgres/pg-helpers';
import { Batch, HubId } from '../store/types';
import {
  BatchRepository,
  CreateBatchInput,
  UpdateBatchInput,
} from './batch.repository';

interface BatchRow {
  id: string;
  test_run_id: string | null;
  batch_date: string | Date;
  assigned_hub: HubId;
  assigned_rider_id: string | null;
  cluster_label: number | null;
  is_manually_created: boolean;
  is_confirmed: boolean;
  is_route_optimized: boolean;
  stop_count: number;
  total_distance_km: number | null;
  estimated_duration_hours: number | null;
  created_at: string;
  updated_at: string;
}

function rowToBatch(row: BatchRow): Batch {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    batchDate: toDateKey(row.batch_date),
    assignedHub: row.assigned_hub,
    assignedRiderId: row.assigned_rider_id ?? undefined,
    clusterLabel: row.cluster_label ?? 0,
    isManuallyCreated: row.is_manually_created,
    isConfirmed: row.is_confirmed,
    isRouteOptimized: row.is_route_optimized,
    stopCount: row.stop_count,
    totalDistanceKm: row.total_distance_km ?? undefined,
    estimatedDurationHours: row.estimated_duration_hours ?? undefined,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function patchToRow(patch: UpdateBatchInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.batchDate !== undefined) out.batch_date = patch.batchDate;
  if (patch.assignedHub !== undefined) out.assigned_hub = patch.assignedHub;
  if (patch.assignedRiderId !== undefined) {
    out.assigned_rider_id = patch.assignedRiderId;
  }
  if (patch.clusterLabel !== undefined) out.cluster_label = patch.clusterLabel;
  if (patch.isManuallyCreated !== undefined) {
    out.is_manually_created = patch.isManuallyCreated;
  }
  if (patch.isConfirmed !== undefined) out.is_confirmed = patch.isConfirmed;
  if (patch.isRouteOptimized !== undefined) {
    out.is_route_optimized = patch.isRouteOptimized;
  }
  if (patch.stopCount !== undefined) out.stop_count = patch.stopCount;
  if (patch.totalDistanceKm !== undefined) {
    out.total_distance_km = patch.totalDistanceKm ?? null;
  }
  if (patch.estimatedDurationHours !== undefined) {
    out.estimated_duration_hours = patch.estimatedDurationHours ?? null;
  }
  out.updated_at = new Date().toISOString();
  return out;
}

@Injectable()
export class PostgresBatchRepository extends BatchRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async list(): Promise<Batch[]> {
    const { rows } = await this.pg.query<BatchRow>(
      'SELECT * FROM batches ORDER BY created_at DESC',
    );
    return rows.map(rowToBatch);
  }

  async listForDate(date: string): Promise<Batch[]> {
    const { rows } = await this.pg.query<BatchRow>(
      'SELECT * FROM batches WHERE batch_date = $1 ORDER BY created_at DESC',
      [date],
    );
    return rows.map(rowToBatch);
  }

  async listForRider(riderProfileId: string, date?: string): Promise<Batch[]> {
    const params: unknown[] = [riderProfileId];
    let sql =
      'SELECT * FROM batches WHERE assigned_rider_id = $1 AND is_confirmed = true';
    if (date) {
      params.push(date);
      sql += ` AND batch_date = $${params.length}`;
    }
    sql += ' ORDER BY created_at DESC';
    const { rows } = await this.pg.query<BatchRow>(sql, params);
    return rows.map(rowToBatch);
  }

  async getById(id: string): Promise<Batch | undefined> {
    const { rows } = await this.pg.query<BatchRow>(
      'SELECT * FROM batches WHERE id = $1',
      [id],
    );
    return rows[0] ? rowToBatch(rows[0]) : undefined;
  }

  async create(input: CreateBatchInput): Promise<Batch> {
    const { rows } = await this.pg.query<BatchRow>(
      `INSERT INTO batches
         (batch_date, test_run_id, assigned_hub, assigned_rider_id, cluster_label,
          is_manually_created, is_confirmed, is_route_optimized, stop_count,
          total_distance_km, estimated_duration_hours)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) RETURNING *`,
      [
        input.batchDate,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.assignedHub,
        input.assignedRiderId ?? null,
        input.clusterLabel,
        input.isManuallyCreated,
        input.isConfirmed,
        input.isRouteOptimized,
        input.stopCount,
        input.totalDistanceKm ?? null,
        input.estimatedDurationHours ?? null,
      ],
    );
    return rowToBatch(rows[0]);
  }

  async update(id: string, patch: UpdateBatchInput): Promise<Batch> {
    const { clause, values } = buildSet(patchToRow(patch));
    const { rows } = await this.pg.query<BatchRow>(
      `UPDATE batches SET ${clause} WHERE id = $${values.length + 1} RETURNING *`,
      [...values, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Batch not found');
    }
    return rowToBatch(rows[0]);
  }

  async delete(id: string): Promise<void> {
    await this.pg.query('DELETE FROM batches WHERE id = $1', [id]);
  }
}
