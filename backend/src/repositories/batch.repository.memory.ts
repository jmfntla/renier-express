import { Injectable, NotFoundException } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { Batch } from '../store/types';
import {
  BatchRepository,
  CreateBatchInput,
  UpdateBatchInput,
} from './batch.repository';

@Injectable()
export class InMemoryBatchRepository extends BatchRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  list(): Promise<Batch[]> {
    return Promise.resolve(this.store.listBatches());
  }

  listForDate(date: string): Promise<Batch[]> {
    return Promise.resolve(
      this.store.listBatches().filter((batch) => batch.batchDate === date),
    );
  }

  listForRider(riderProfileId: string, date?: string): Promise<Batch[]> {
    return Promise.resolve(
      this.store
        .listBatches()
        .filter(
          (batch) =>
            batch.assignedRiderId === riderProfileId &&
            batch.isConfirmed &&
            (!date || batch.batchDate === date),
        ),
    );
  }

  getById(id: string): Promise<Batch | undefined> {
    return Promise.resolve(this.store.getBatch(id));
  }

  create(input: CreateBatchInput): Promise<Batch> {
    return Promise.resolve(this.store.createBatch(withRequestTestRunId(input)));
  }

  update(id: string, patch: UpdateBatchInput): Promise<Batch> {
    const batch = this.store.getBatch(id);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }
    const updated: Batch = {
      ...batch,
      ...patch,
      assignedRiderId:
        patch.assignedRiderId === null
          ? undefined
          : (patch.assignedRiderId ?? batch.assignedRiderId),
      clusterLabel:
        patch.clusterLabel === null
          ? batch.clusterLabel
          : (patch.clusterLabel ?? batch.clusterLabel),
    };
    return Promise.resolve(this.store.saveBatch(updated));
  }

  delete(id: string): Promise<void> {
    const deleted = this.store.deleteBatch(id);
    if (!deleted) {
      throw new NotFoundException('Batch not found');
    }
    return Promise.resolve();
  }
}
