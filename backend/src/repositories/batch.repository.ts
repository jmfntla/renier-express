import { Batch } from '../store/types';

export type CreateBatchInput = Omit<Batch, 'id' | 'createdAt' | 'updatedAt'>;

export type UpdateBatchInput = Partial<
  Omit<
    Batch,
    'id' | 'createdAt' | 'updatedAt' | 'assignedRiderId' | 'clusterLabel'
  >
> & {
  assignedRiderId?: string | null;
  clusterLabel?: number | null;
};

export abstract class BatchRepository {
  abstract list(): Promise<Batch[]>;
  abstract listForDate(date: string): Promise<Batch[]>;
  abstract listForRider(
    riderProfileId: string,
    date?: string,
  ): Promise<Batch[]>;
  abstract getById(id: string): Promise<Batch | undefined>;
  abstract create(input: CreateBatchInput): Promise<Batch>;
  abstract update(id: string, patch: UpdateBatchInput): Promise<Batch>;
  abstract delete(id: string): Promise<void>;
}
