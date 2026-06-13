import { OrderStatusHistory } from '../store/types';

export type CreateOrderStatusHistoryInput = Omit<
  OrderStatusHistory,
  'id' | 'createdAt'
>;

export abstract class OrderStatusHistoryRepository {
  abstract listForOrder(orderId: string): Promise<OrderStatusHistory[]>;
  abstract listAll(): Promise<OrderStatusHistory[]>;
  abstract create(
    input: CreateOrderStatusHistoryInput,
  ): Promise<OrderStatusHistory>;
}
