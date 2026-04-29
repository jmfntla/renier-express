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
    | 'recipientId'
    | 'timeWindowPreference'
  >
> & {
  cancelledAt?: string | null;
  cancelledBy?: string | null;
  cancellationReason?: string | null;
  itemPhotoPath?: string | null;
  paymentStatus?: Order['paymentStatus'] | null;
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
