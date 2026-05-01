import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { ProofOfDelivery } from '../store/types';
import {
  CreateProofOfDeliveryInput,
  ProofOfDeliveryRepository,
} from './proof-of-delivery.repository';

@Injectable()
export class InMemoryProofOfDeliveryRepository extends ProofOfDeliveryRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  getForOrder(orderId: string): Promise<ProofOfDelivery | undefined> {
    return Promise.resolve(this.store.getProofOfDeliveryForOrder(orderId));
  }

  create(input: CreateProofOfDeliveryInput): Promise<ProofOfDelivery> {
    return Promise.resolve(
      this.store.createProofOfDelivery(withRequestTestRunId(input)),
    );
  }
}
