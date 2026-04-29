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
  abstract getById(id: string): Promise<Stop | undefined>;
  abstract create(input: CreateStopInput): Promise<Stop>;
  abstract update(id: string, patch: UpdateStopInput): Promise<Stop>;
}
