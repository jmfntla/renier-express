import { Order } from '../store/types';

export type CreateOrderInput = Omit<Order, 'id' | 'createdAt' | 'updatedAt'>;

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

export abstract class OrderRepository {
  abstract list(): Promise<Order[]>;
  abstract listForSender(senderId: string): Promise<Order[]>;
  abstract getById(id: string): Promise<Order | undefined>;
  abstract create(input: CreateOrderInput): Promise<Order>;
  abstract update(id: string, patch: UpdateOrderInput): Promise<Order>;
  abstract countForDeliveryDate(date: string): Promise<number>;
  abstract countCreatedOnDate(date: Date): Promise<number>;
}
