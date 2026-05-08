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
}
