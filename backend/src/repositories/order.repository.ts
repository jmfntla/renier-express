import { Order } from '../store/types';

export type CreateOrderInput = Omit<
  Order,
  'id' | 'createdAt' | 'updatedAt' | 'anonymizedAt'
>;

export type UpdateOrderInput = Partial<
  Omit<
    Order,
    | 'id'
    | 'createdAt'
    | 'updatedAt'
    | 'cancelledAt'
    | 'cancelledBy'
    | 'cancellationReason'
    | 'itemPhotoPath'
    | 'paymentStatus'
    | 'paymentOnDelivery'
    | 'codAmount'
    | 'deliveryFeeAmount'
    | 'totalCollectionAmount'
    | 'recipientId'
    | 'timeWindowPreference'
    | 'intradayExpiresAt'
  >
> & {
  intradayExpiresAt?: string | null;
  cancelledAt?: string | null;
  cancelledBy?: string | null;
  cancellationReason?: string | null;
  itemPhotoPath?: string | null;
  paymentStatus?: Order['paymentStatus'] | null;
  paymentOnDelivery?: Order['paymentOnDelivery'] | null;
  codAmount?: Order['codAmount'] | null;
  deliveryFeeAmount?: Order['deliveryFeeAmount'] | null;
  totalCollectionAmount?: Order['totalCollectionAmount'] | null;
  recipientId?: string | null;
  timeWindowPreference?: Order['timeWindowPreference'] | null;
};

export interface OrderPageQuery {
  limit: number;
  offset: number;
  /** Matched against reference code, recipient name, and dropoff address. */
  search?: string;
  senderId?: string;
}

export abstract class OrderRepository {
  abstract list(): Promise<Order[]>;
  abstract listForSender(senderId: string): Promise<Order[]>;

  /**
   * A bounded slice plus the total, so clients can page instead of receiving
   * the entire orders table and slicing it locally.
   */
  abstract listPage(
    query: OrderPageQuery,
  ): Promise<{ items: Order[]; total: number }>;
  abstract getById(id: string): Promise<Order | undefined>;
  abstract create(input: CreateOrderInput): Promise<Order>;
  abstract update(id: string, patch: UpdateOrderInput): Promise<Order>;
  abstract countForDeliveryDate(date: string): Promise<number>;

  abstract countRetainable(cutoff: string): Promise<number>;
  abstract retentionBatch(
    cutoff: string,
    excludedIds?: string[],
    onlyId?: string,
  ): Promise<Order[]>;
  abstract anonymizeBatch(ids: string[], at: string): Promise<number>;
  abstract retentionPhotoBatch(after: string): Promise<Order[]>;
  abstract clearRetainedPhoto(id: string, path: string): Promise<boolean>;
}
