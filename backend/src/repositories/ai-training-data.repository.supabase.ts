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
  booking_date: string | null;
  booking_count_for_date: number | null;
  created_at: string;
}

function rowToData(row: AiTrainingDataRow): AiTrainingData {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    bookingDate: row.booking_date ?? '',
    bookingCountForDate: row.booking_count_for_date ?? 0,
    createdAt: row.created_at,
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
    const { data, error } = await this.client
      .from('ai_training_data')
      .select(
        'id, test_run_id, order_id, booking_date, booking_count_for_date, created_at',
      )
      .order('created_at', { ascending: false })
      .returns<AiTrainingDataRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list ai_training_data: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToData);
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
      .insert({
        order_id: input.orderId,
        test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
        booking_date: input.bookingDate,
        booking_count_for_date: input.bookingCountForDate,
      })
      .select(
        'id, test_run_id, order_id, booking_date, booking_count_for_date, created_at',
      )
      .single<AiTrainingDataRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create ai_training_data: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToData(data);
  }
}
