import { Injectable, NotFoundException } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { buildSet, toDateKey } from '../postgres/pg-helpers';
import { HubId, Stop, StopType, TimeWindow } from '../store/types';
import {
  CreateStopInput,
  StopRepository,
  UpdateStopInput,
} from './stop.repository';

interface StopRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  type: StopType;
  scheduled_date: string | Date;
  address: string;
  latitude: number;
  longitude: number;
  contact_name: string;
  contact_number: string;
  batch_id: string | null;
  route_sequence_index: number | null;
  assigned_hub: HubId | null;
  is_completed: boolean;
  completed_at: string | null;
  completed_by_rider_id: string | null;
  commission_php: number | null;
  rider_remarks: string | null;
  time_window_preference: TimeWindow | null;
  is_priority: boolean;
  created_at: string;
}

function rowToStop(row: StopRow): Stop {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    type: row.type,
    scheduledDate: toDateKey(row.scheduled_date),
    address: row.address,
    latitude: row.latitude,
    longitude: row.longitude,
    contactName: row.contact_name,
    contactNumber: row.contact_number,
    batchId: row.batch_id ?? undefined,
    routeSequenceIndex: row.route_sequence_index ?? undefined,
    assignedHub: row.assigned_hub ?? 'makati',
    isCompleted: row.is_completed,
    completedAt: row.completed_at ?? undefined,
    completedByRiderId: row.completed_by_rider_id ?? undefined,
    commissionPhp: row.commission_php ?? undefined,
    riderRemarks: row.rider_remarks ?? undefined,
    timeWindowPreference: row.time_window_preference ?? undefined,
    isPriority: row.is_priority,
    createdAt: row.created_at,
  };
}

function patchToRow(patch: UpdateStopInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.type !== undefined) out.type = patch.type;
  if (patch.scheduledDate !== undefined)
    out.scheduled_date = patch.scheduledDate;
  if (patch.address !== undefined) out.address = patch.address;
  if (patch.latitude !== undefined) out.latitude = patch.latitude;
  if (patch.longitude !== undefined) out.longitude = patch.longitude;
  if (patch.contactName !== undefined) out.contact_name = patch.contactName;
  if (patch.contactNumber !== undefined)
    out.contact_number = patch.contactNumber;
  if (patch.batchId !== undefined) out.batch_id = patch.batchId;
  if (patch.routeSequenceIndex !== undefined) {
    out.route_sequence_index = patch.routeSequenceIndex;
  }
  if (patch.assignedHub !== undefined) out.assigned_hub = patch.assignedHub;
  if (patch.isCompleted !== undefined) out.is_completed = patch.isCompleted;
  if (patch.completedAt !== undefined) out.completed_at = patch.completedAt;
  if (patch.completedByRiderId !== undefined) {
    out.completed_by_rider_id = patch.completedByRiderId;
  }
  if (patch.commissionPhp !== undefined) {
    out.commission_php = patch.commissionPhp;
  }
  if (patch.riderRemarks !== undefined) out.rider_remarks = patch.riderRemarks;
  if (patch.timeWindowPreference !== undefined) {
    out.time_window_preference = patch.timeWindowPreference;
  }
  if (patch.isPriority !== undefined) out.is_priority = patch.isPriority;
  return out;
}

@Injectable()
export class PostgresStopRepository extends StopRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async list(): Promise<Stop[]> {
    const { rows } = await this.pg.query<StopRow>(
      'SELECT * FROM stops ORDER BY created_at ASC',
    );
    return rows.map(rowToStop);
  }

  async listForOrder(orderId: string): Promise<Stop[]> {
    const { rows } = await this.pg.query<StopRow>(
      'SELECT * FROM stops WHERE order_id = $1 ORDER BY created_at ASC',
      [orderId],
    );
    return rows.map(rowToStop);
  }

  async listCompletedForRider(
    riderId: string,
    range?: { from?: string; to?: string },
  ): Promise<Stop[]> {
    const conditions = ['completed_by_rider_id = $1', 'is_completed = true'];
    const params: unknown[] = [riderId];
    if (range?.from) {
      params.push(range.from);
      conditions.push(`completed_at >= $${params.length}::date`);
    }
    if (range?.to) {
      params.push(range.to);
      conditions.push(`completed_at < ($${params.length}::date + 1)`);
    }
    const { rows } = await this.pg.query<StopRow>(
      `SELECT * FROM stops WHERE ${conditions.join(' AND ')} ORDER BY completed_at DESC`,
      params,
    );
    return rows.map(rowToStop);
  }

  async getById(id: string): Promise<Stop | undefined> {
    const { rows } = await this.pg.query<StopRow>(
      'SELECT * FROM stops WHERE id = $1',
      [id],
    );
    return rows[0] ? rowToStop(rows[0]) : undefined;
  }

  async create(input: CreateStopInput): Promise<Stop> {
    const { rows } = await this.pg.query<StopRow>(
      `INSERT INTO stops
         (order_id, type, scheduled_date, address, latitude, longitude,
          contact_name, contact_number, test_run_id, batch_id, route_sequence_index,
          assigned_hub, is_completed, completed_at, rider_remarks,
          time_window_preference, is_priority)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17)
       RETURNING *`,
      [
        input.orderId,
        input.type,
        input.scheduledDate,
        input.address,
        input.latitude,
        input.longitude,
        input.contactName,
        input.contactNumber,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.batchId ?? null,
        input.routeSequenceIndex ?? null,
        input.assignedHub,
        input.isCompleted,
        input.completedAt ?? null,
        input.riderRemarks ?? null,
        input.timeWindowPreference ?? null,
        input.isPriority,
      ],
    );
    return rowToStop(rows[0]);
  }

  async update(id: string, patch: UpdateStopInput): Promise<Stop> {
    const row = patchToRow(patch);
    if (Object.keys(row).length === 0) {
      const existing = await this.getById(id);
      if (!existing) throw new NotFoundException('Stop not found');
      return existing;
    }
    const { clause, values } = buildSet(row);
    const { rows } = await this.pg.query<StopRow>(
      `UPDATE stops SET ${clause} WHERE id = $${values.length + 1} RETURNING *`,
      [...values, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Stop not found');
    }
    return rowToStop(rows[0]);
  }

  async lockForRetention(orderIds: string[]): Promise<Stop[]> {
    const { rows } = await this.pg.query<StopRow>(
      'SELECT * FROM stops WHERE order_id = ANY($1::uuid[]) ORDER BY order_id, created_at, id FOR UPDATE',
      [orderIds],
    );
    return rows.map(rowToStop);
  }

  async anonymizeForOrders(ids: string[]): Promise<void> {
    await this.pg.query(
      `UPDATE stops SET contact_name = 'Anonymized', contact_number = '', address = 'Anonymized', rider_remarks = NULL, latitude = round(latitude::numeric, 2), longitude = round(longitude::numeric, 2) WHERE order_id = ANY($1::uuid[])`,
      [ids],
    );
  }
}
