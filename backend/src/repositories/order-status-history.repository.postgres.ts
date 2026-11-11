import { Injectable } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { OrderStatus, OrderStatusHistory } from '../store/types';
import {
  CreateOrderStatusHistoryInput,
  OrderStatusHistoryRepository,
} from './order-status-history.repository';

interface OrderStatusHistoryRow {
  id: string;
  test_run_id: string | null;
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
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    fromStatus: row.from_status ?? undefined,
    toStatus: row.to_status,
    changedBy: row.changed_by ?? undefined,
    remarks: row.remarks ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class PostgresOrderStatusHistoryRepository extends OrderStatusHistoryRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async listForOrder(orderId: string): Promise<OrderStatusHistory[]> {
    const { rows } = await this.pg.query<OrderStatusHistoryRow>(
      'SELECT * FROM order_status_history WHERE order_id = $1 ORDER BY created_at ASC',
      [orderId],
    );
    return rows.map(rowToHistory);
  }

  async listAll(): Promise<OrderStatusHistory[]> {
    const { rows } = await this.pg.query<OrderStatusHistoryRow>(
      'SELECT * FROM order_status_history ORDER BY created_at ASC',
    );
    return rows.map(rowToHistory);
  }

  async listRecent(limit: number): Promise<OrderStatusHistory[]> {
    const { rows } = await this.pg.query<OrderStatusHistoryRow>(
      'SELECT * FROM order_status_history ORDER BY created_at DESC LIMIT $1',
      [limit],
    );
    return rows.map(rowToHistory);
  }

  async create(
    input: CreateOrderStatusHistoryInput,
  ): Promise<OrderStatusHistory> {
    const { rows } = await this.pg.query<OrderStatusHistoryRow>(
      `INSERT INTO order_status_history
         (order_id, test_run_id, from_status, to_status, changed_by, remarks)
       VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
      [
        input.orderId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.fromStatus ?? null,
        input.toStatus,
        input.changedBy ?? null,
        input.remarks ?? null,
      ],
    );
    return rowToHistory(rows[0]);
  }

  async lockRemarksForRetention(
    orderIds: string[],
  ): Promise<OrderStatusHistory[]> {
    const { rows } = await this.pg.query<OrderStatusHistoryRow>(
      'SELECT * FROM order_status_history WHERE order_id = ANY($1::uuid[]) AND remarks IS NOT NULL ORDER BY order_id, created_at, id FOR UPDATE',
      [orderIds],
    );
    return rows.map(rowToHistory);
  }

  async clearRemarksForOrders(ids: string[]): Promise<void> {
    await this.pg.query(
      `UPDATE order_status_history SET remarks = NULL WHERE order_id = ANY($1::uuid[])`,
      [ids],
    );
  }
}
