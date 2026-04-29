import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { OrderStatus, OrderStatusHistory } from '../store/types';
import {
  CreateOrderStatusHistoryInput,
  OrderStatusHistoryRepository,
} from './order-status-history.repository';

interface OrderStatusHistoryRow {
  id: string;
  order_id: string;
  from_status: OrderStatus | null;
  to_status: OrderStatus;
  changed_by: string | null;
  remarks: string | null;
  created_at: string;
}

function rowToHistory(row: OrderStatusHistoryRow): OrderStatusHistory {
  return {
    id: row.id,
    orderId: row.order_id,
    fromStatus: row.from_status ?? undefined,
    toStatus: row.to_status,
    changedBy: row.changed_by ?? undefined,
    remarks: row.remarks ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class SupabaseOrderStatusHistoryRepository extends OrderStatusHistoryRepository {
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

  async listForOrder(orderId: string): Promise<OrderStatusHistory[]> {
    const { data, error } = await this.client
      .from('order_status_history')
      .select('*')
      .eq('order_id', orderId)
      .order('created_at', { ascending: true })
      .returns<OrderStatusHistoryRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list order history: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToHistory);
  }

  async create(
    input: CreateOrderStatusHistoryInput,
  ): Promise<OrderStatusHistory> {
    const { data, error } = await this.client
      .from('order_status_history')
      .insert({
        order_id: input.orderId,
        from_status: input.fromStatus ?? null,
        to_status: input.toStatus,
        changed_by: input.changedBy ?? null,
        remarks: input.remarks ?? null,
      })
      .select('*')
      .single<OrderStatusHistoryRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create order history: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToHistory(data);
  }
}
