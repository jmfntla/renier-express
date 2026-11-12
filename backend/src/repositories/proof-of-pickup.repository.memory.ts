import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { ProofOfPickup } from '../store/types';
import {
  CreateProofOfPickupInput,
  ProofOfPickupRepository,
} from './proof-of-pickup.repository';

@Injectable()
export class InMemoryProofOfPickupRepository extends ProofOfPickupRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  getForOrder(orderId: string): Promise<ProofOfPickup | undefined> {
    return Promise.resolve(this.store.getProofOfPickupForOrder(orderId));
  }

  create(input: CreateProofOfPickupInput): Promise<ProofOfPickup> {
    return Promise.resolve(
      this.store.createProofOfPickup(withRequestTestRunId(input)),
    );
  }

  countEvidence(cutoff: string): Promise<number> {
    return Promise.resolve(this.store.retentionProofOfPickupCount(cutoff));
  }

  evidenceBatch(cutoff: string, after: string): Promise<ProofOfPickup[]> {
    return Promise.resolve(
      this.store.retentionProofOfPickupBatch(cutoff, after),
    );
  }

  clearEvidence(
    id: string,
    photo?: string,
    signature?: string,
  ): Promise<boolean> {
    return Promise.resolve(this.store.retentionProofOfPickupClear(id, photo));
  }
  lockForRetention(id: string): Promise<ProofOfPickup | undefined> {
    const row = this.store.listProofOfPickup().find((item) => item.id === id);
    return Promise.resolve(row ? { ...row } : undefined);
  }
  lockRemarksForRetention(orderIds: string[]): Promise<ProofOfPickup[]> {
    return Promise.resolve(
      this.store
        .listProofOfPickup()
        .filter((row) => orderIds.includes(row.orderId) && row.remarks != null)
        .map((row) => ({ ...row })),
    );
  }
  clearRemarksForOrders(ids: string[]): Promise<void> {
    this.store.retentionProofOfPickupRemarks(ids);
    return Promise.resolve();
  }
}
