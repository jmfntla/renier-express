import { ProofOfPickup } from '../store/types';

export type CreateProofOfPickupInput = Omit<ProofOfPickup, 'id' | 'createdAt'>;

export abstract class ProofOfPickupRepository {
  abstract getForOrder(orderId: string): Promise<ProofOfPickup | undefined>;
  abstract create(input: CreateProofOfPickupInput): Promise<ProofOfPickup>;

  abstract countEvidence(cutoff: string): Promise<number>;
  abstract evidenceBatch(
    cutoff: string,
    after: string,
  ): Promise<ProofOfPickup[]>;
  abstract clearEvidence(
    id: string,
    photo?: string,
    signature?: string,
  ): Promise<boolean>;
  abstract clearRemarksForOrders(ids: string[]): Promise<void>;
}
