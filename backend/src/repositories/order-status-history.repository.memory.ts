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

  create(input: CreateOrderStatusHistoryInput): Promise<OrderStatusHistory> {
    return Promise.resolve(
      this.store.addOrderHistory(withRequestTestRunId(input)),
    );
  }
}
