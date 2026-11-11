import { OrderStatusHistory } from '../store/types';

export type CreateOrderStatusHistoryInput = Omit<
  OrderStatusHistory,
  'id' | 'createdAt'
>;

export abstract class OrderStatusHistoryRepository {
  abstract listForOrder(orderId: string): Promise<OrderStatusHistory[]>;
  abstract listAll(): Promise<OrderStatusHistory[]>;

  /**
   * The N most recent transitions, newest first. The activity feed used to
   * pull the entire history table and sort it in Node just to show ten rows.
   */
  abstract listRecent(limit: number): Promise<OrderStatusHistory[]>;
  abstract create(
    input: CreateOrderStatusHistoryInput,
  ): Promise<OrderStatusHistory>;

  /**
   * Row-locks and returns the orders' history rows that carry remarks, so
   * retention can archive them before clearRemarksForOrders. Call inside a
   * UnitOfWork.
   */
  abstract lockRemarksForRetention(
    orderIds: string[],
  ): Promise<OrderStatusHistory[]>;
  abstract clearRemarksForOrders(ids: string[]): Promise<void>;
}
