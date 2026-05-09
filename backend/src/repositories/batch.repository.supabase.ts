import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { Batch, HubId } from '../store/types';
import {
  BatchRepository,
  CreateBatchInput,
  UpdateBatchInput,
} from './batch.repository';

interface BatchRow {
  id: string;
  test_run_id: string | null;
  batch_date: string;
  assigned_hub: HubId;
  assigned_rider_id: string | null;
  cluster_label: number | null;
  is_manually_created: boolean;
  is_confirmed: boolean;
  is_route_optimized: boolean;
  stop_count: number;
  created_at: string;
  updated_at: string;
}

function rowToBatch(row: BatchRow): Batch {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    batchDate: row.batch_date,
    assignedHub: row.assigned_hub,
    assignedRiderId: row.assigned_rider_id ?? undefined,
    clusterLabel: row.cluster_label ?? 0,
    isManuallyCreated: row.is_manually_created,
    isConfirmed: row.is_confirmed,
    isRouteOptimized: row.is_route_optimized,
    stopCount: row.stop_count,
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
  out.updated_at = new Date().toISOString();
  return out;
}

@Injectable()
export class SupabaseBatchRepository extends BatchRepository {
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

  async list(): Promise<Batch[]> {
    const { data, error } = await this.client
      .from('batches')
      .select('*')
      .order('created_at', { ascending: false })
      .returns<BatchRow[]>();
    if (error) {
      throw new InternalServerErrorException(`list batches: ${error.message}`);
    }
    return (data ?? []).map(rowToBatch);
  }

  async listForDate(date: string): Promise<Batch[]> {
    const { data, error } = await this.client
      .from('batches')
      .select('*')
      .eq('batch_date', date)
      .order('created_at', { ascending: false })
      .returns<BatchRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list batches for date: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToBatch);
  }

  async listForRider(riderProfileId: string, date?: string): Promise<Batch[]> {
    let query = this.client
      .from('batches')
      .select('*')
      .eq('assigned_rider_id', riderProfileId)
      .eq('is_confirmed', true);
    if (date) {
      query = query.eq('batch_date', date);
    }
    const { data, error } = await query
      .order('created_at', { ascending: false })
      .returns<BatchRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list rider batches: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToBatch);
  }

  async getById(id: string): Promise<Batch | undefined> {
    const { data, error } = await this.client
      .from('batches')
      .select('*')
      .eq('id', id)
      .maybeSingle<BatchRow>();
    if (error) {
      throw new InternalServerErrorException(`get batch: ${error.message}`);
    }
    return data ? rowToBatch(data) : undefined;
  }

  async create(input: CreateBatchInput): Promise<Batch> {
    const { data, error } = await this.client
      .from('batches')
      .insert({
        batch_date: input.batchDate,
        test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
        assigned_hub: input.assignedHub,
        assigned_rider_id: input.assignedRiderId ?? null,
        cluster_label: input.clusterLabel,
        is_manually_created: input.isManuallyCreated,
        is_confirmed: input.isConfirmed,
        is_route_optimized: input.isRouteOptimized,
        stop_count: input.stopCount,
      })
      .select('*')
      .single<BatchRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create batch: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToBatch(data);
  }

  async update(id: string, patch: UpdateBatchInput): Promise<Batch> {
    const { data, error } = await this.client
      .from('batches')
      .update(patchToRow(patch))
      .eq('id', id)
      .select('*')
      .maybeSingle<BatchRow>();
    if (error) {
      throw new InternalServerErrorException(`update batch: ${error.message}`);
    }
    if (!data) {
      throw new NotFoundException('Batch not found');
    }
    return rowToBatch(data);
  }

  async delete(id: string): Promise<void> {
    const { error } = await this.client.from('batches').delete().eq('id', id);
    if (error) {
      throw new InternalServerErrorException(`delete batch: ${error.message}`);
    }
  }
}
