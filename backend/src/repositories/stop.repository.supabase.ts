import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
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
  scheduled_date: string;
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
    scheduledDate: row.scheduled_date,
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
  if (patch.riderRemarks !== undefined) out.rider_remarks = patch.riderRemarks;
  if (patch.timeWindowPreference !== undefined) {
    out.time_window_preference = patch.timeWindowPreference;
  }
  if (patch.isPriority !== undefined) out.is_priority = patch.isPriority;
  return out;
}

@Injectable()
export class SupabaseStopRepository extends StopRepository {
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

  async list(): Promise<Stop[]> {
    const { data, error } = await this.client
      .from('stops')
      .select('*')
      .order('created_at', { ascending: true })
      .returns<StopRow[]>();
    if (error) {
      throw new InternalServerErrorException(`list stops: ${error.message}`);
    }
    return (data ?? []).map(rowToStop);
  }

  async listForOrder(orderId: string): Promise<Stop[]> {
    const { data, error } = await this.client
      .from('stops')
      .select('*')
      .eq('order_id', orderId)
      .order('created_at', { ascending: true })
      .returns<StopRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list order stops: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToStop);
  }

  async getById(id: string): Promise<Stop | undefined> {
    const { data, error } = await this.client
      .from('stops')
      .select('*')
      .eq('id', id)
      .maybeSingle<StopRow>();
    if (error) {
      throw new InternalServerErrorException(`get stop: ${error.message}`);
    }
    return data ? rowToStop(data) : undefined;
  }

  async create(input: CreateStopInput): Promise<Stop> {
    const { data, error } = await this.client
      .from('stops')
      .insert({
        order_id: input.orderId,
        type: input.type,
        scheduled_date: input.scheduledDate,
        address: input.address,
        latitude: input.latitude,
        longitude: input.longitude,
        contact_name: input.contactName,
        contact_number: input.contactNumber,
        test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
        batch_id: input.batchId ?? null,
        route_sequence_index: input.routeSequenceIndex ?? null,
        assigned_hub: input.assignedHub,
        is_completed: input.isCompleted,
        completed_at: input.completedAt ?? null,
        rider_remarks: input.riderRemarks ?? null,
        time_window_preference: input.timeWindowPreference ?? null,
        is_priority: input.isPriority,
      })
      .select('*')
      .single<StopRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create stop: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToStop(data);
  }

  async update(id: string, patch: UpdateStopInput): Promise<Stop> {
    const { data, error } = await this.client
      .from('stops')
      .update(patchToRow(patch))
      .eq('id', id)
      .select('*')
      .maybeSingle<StopRow>();
    if (error) {
      throw new InternalServerErrorException(`update stop: ${error.message}`);
    }
    if (!data) {
      throw new NotFoundException('Stop not found');
    }
    return rowToStop(data);
  }
}
