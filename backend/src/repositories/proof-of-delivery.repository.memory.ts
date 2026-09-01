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

  collectedTotalsByRider(): Promise<Record<string, number>> {
    const totals: Record<string, number> = {};
    for (const pod of this.store.listProofOfDelivery()) {
      if (pod.paymentStatus !== 'paid' || pod.amountCollected == null) continue;
      totals[pod.riderId] = (totals[pod.riderId] ?? 0) + pod.amountCollected;
    }
    return Promise.resolve(totals);
  }

  listShortfalls(): Promise<ProofOfDelivery[]> {
    return Promise.resolve(
      this.store.listProofOfDelivery().filter((pod) => {
        if (pod.amountCollected == null) return false;
        const order = this.store.getOrder(pod.orderId);
        const expected = order?.totalCollectionAmount;
        return expected != null && pod.amountCollected < expected;
      }),
    );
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
