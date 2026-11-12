import { Stop } from '../store/types';

export type CreateStopInput = Omit<Stop, 'id' | 'createdAt'>;

export type UpdateStopInput = Partial<
  Omit<
    Stop,
    | 'id'
    | 'orderId'
    | 'createdAt'
    | 'batchId'
    | 'completedAt'
    | 'riderRemarks'
    | 'routeSequenceIndex'
    | 'timeWindowPreference'
  >
> & {
  batchId?: string | null;
  completedAt?: string | null;
  riderRemarks?: string | null;
  routeSequenceIndex?: number | null;
  timeWindowPreference?: Stop['timeWindowPreference'] | null;
};

export abstract class StopRepository {
  abstract list(): Promise<Stop[]>;
  abstract listForOrder(orderId: string): Promise<Stop[]>;

  /**
   * Completed stops credited to one rider, optionally bounded by completion
   * date. Replaces loading every stop in the system to price one rider's
   * earnings.
   */
  abstract listCompletedForRider(
    riderId: string,
    range?: { from?: string; to?: string },
  ): Promise<Stop[]>;
  abstract getById(id: string): Promise<Stop | undefined>;
  abstract create(input: CreateStopInput): Promise<Stop>;
  abstract update(id: string, patch: UpdateStopInput): Promise<Stop>;

  /**
   * Row-locks and returns the orders' stops so retention can archive what
   * anonymizeForOrders is about to overwrite. Call inside a UnitOfWork.
   */
  abstract lockForRetention(orderIds: string[]): Promise<Stop[]>;
  abstract anonymizeForOrders(ids: string[]): Promise<void>;
}
