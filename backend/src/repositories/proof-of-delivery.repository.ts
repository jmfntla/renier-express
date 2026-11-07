import { ProofOfDelivery } from '../store/types';

export type CreateProofOfDeliveryInput = Omit<
  ProofOfDelivery,
  'id' | 'createdAt'
>;

export abstract class ProofOfDeliveryRepository {
  abstract getForOrder(orderId: string): Promise<ProofOfDelivery | undefined>;
  abstract create(input: CreateProofOfDeliveryInput): Promise<ProofOfDelivery>;

  /**
   * Cash actually collected, totalled per rider. Aggregated in the database so
   * the cash report never loads every proof-of-delivery row.
   */
  abstract collectedTotalsByRider(): Promise<Record<string, number>>;

  /** Deliveries where less than the order total was collected. */
  abstract listShortfalls(): Promise<ProofOfDelivery[]>;

  abstract countEvidence(cutoff: string): Promise<number>;
  abstract evidenceBatch(
    cutoff: string,
    after: string,
  ): Promise<ProofOfDelivery[]>;
  abstract clearEvidence(
    id: string,
    photo?: string,
    signature?: string,
  ): Promise<boolean>;
  abstract clearRemarksForOrders(ids: string[]): Promise<void>;
}
