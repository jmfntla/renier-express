import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { AiTrainingData } from '../store/types';
import {
  AiTrainingDataRepository,
  CreateAiTrainingDataInput,
} from './ai-training-data.repository';

interface AiTrainingDataRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  distance_km: number | null;
  day_of_week: number | null;
  hour_of_day: number | null;
  area_cluster: number | null;
  batch_size: number | null;
  stop_sequence_position: number | null;
  actual_delivery_duration_minutes: number | null;
  booking_date: string | null;
  booking_count_for_date: number | null;
  created_at: string;
}

const SELECT_COLUMNS =
  'id, test_run_id, order_id, distance_km, day_of_week, hour_of_day, ' +
  'area_cluster, batch_size, stop_sequence_position, ' +
  'actual_delivery_duration_minutes, booking_date, booking_count_for_date, ' +
  'created_at';

function rowToData(row: AiTrainingDataRow): AiTrainingData {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    bookingDate: row.booking_date ?? '',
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

function inputToInsert(input: CreateAiTrainingDataInput) {
  return {
    order_id: input.orderId,
    test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
    distance_km: input.distanceKm ?? null,
    day_of_week: input.dayOfWeek ?? null,
    hour_of_day: input.hourOfDay ?? null,
    area_cluster: input.areaCluster ?? null,
    batch_size: input.batchSize ?? null,
    stop_sequence_position: input.stopSequencePosition ?? null,
    actual_delivery_duration_minutes:
      input.actualDeliveryDurationMinutes ?? null,
    booking_date: input.bookingDate,
    booking_count_for_date: input.bookingCountForDate,
  };
}

@Injectable()
export class SupabaseAiTrainingDataRepository extends AiTrainingDataRepository {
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

  async list(): Promise<AiTrainingData[]> {
    // PostgREST caps a select at ~1000 rows by default, so page through the
    // whole table — the model retrain must see every training row.
    const pageSize = 1000;
    const out: AiTrainingData[] = [];
    for (let from = 0; ; from += pageSize) {
      const { data, error } = await this.client
        .from('ai_training_data')
        .select(SELECT_COLUMNS)
        .order('created_at', { ascending: false })
        .range(from, from + pageSize - 1)
        .returns<AiTrainingDataRow[]>();
      if (error) {
        throw new InternalServerErrorException(
          `list ai_training_data: ${error.message}`,
        );
      }
      const rows = data ?? [];
      out.push(...rows.map(rowToData));
      if (rows.length < pageSize) {
        break;
      }
    }
    return out;
  }

  async count(): Promise<number> {
    const { count, error } = await this.client
      .from('ai_training_data')
      .select('id', { count: 'exact', head: true });
    if (error) {
      throw new InternalServerErrorException(
        `count ai_training_data: ${error.message}`,
      );
    }
    return count ?? 0;
  }

  async create(input: CreateAiTrainingDataInput): Promise<AiTrainingData> {
    const { data, error } = await this.client
      .from('ai_training_data')
      .insert(inputToInsert(input))
      .select(SELECT_COLUMNS)
      .single<AiTrainingDataRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create ai_training_data: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToData(data);
  }

  async createMany(
    inputs: CreateAiTrainingDataInput[],
  ): Promise<AiTrainingData[]> {
    if (inputs.length === 0) {
      return [];
    }
    const { data, error } = await this.client
      .from('ai_training_data')
      .insert(inputs.map(inputToInsert))
      .select(SELECT_COLUMNS)
      .returns<AiTrainingDataRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `createMany ai_training_data: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToData);
  }
}
