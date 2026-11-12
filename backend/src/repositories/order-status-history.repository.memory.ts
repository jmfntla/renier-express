import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { OrderStatusHistory } from '../store/types';
import {
  CreateOrderStatusHistoryInput,
  OrderStatusHistoryRepository,
} from './order-status-history.repository';

@Injectable()
export class InMemoryOrderStatusHistoryRepository extends OrderStatusHistoryRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  listForOrder(orderId: string): Promise<OrderStatusHistory[]> {
    return Promise.resolve(this.store.listOrderHistory(orderId));
  }

  listAll(): Promise<OrderStatusHistory[]> {
    return Promise.resolve(this.store.listAllOrderHistory());
  }

  listRecent(limit: number): Promise<OrderStatusHistory[]> {
    return Promise.resolve(
      [...this.store.listAllOrderHistory()]
        .sort((left, right) => right.createdAt.localeCompare(left.createdAt))
        .slice(0, limit),
    );
  }

  create(input: CreateOrderStatusHistoryInput): Promise<OrderStatusHistory> {
    return Promise.resolve(
      this.store.addOrderHistory(withRequestTestRunId(input)),
    );
  }

  lockRemarksForRetention(orderIds: string[]): Promise<OrderStatusHistory[]> {
    return Promise.resolve(
      this.store
        .listAllOrderHistory()
        .filter((row) => orderIds.includes(row.orderId) && row.remarks != null)
        .map((row) => ({ ...row })),
    );
  }

  clearRemarksForOrders(ids: string[]): Promise<void> {
    this.store.clearHistoryRemarksForRetention(ids);
    return Promise.resolve();
  }
}
