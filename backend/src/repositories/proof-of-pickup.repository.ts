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
  /**
   * Row-locks and returns one proof so retention can archive what
   * clearEvidence is about to overwrite. Call inside a UnitOfWork.
   */
  abstract lockForRetention(id: string): Promise<ProofOfPickup | undefined>;
  /**
   * Row-locks and returns the orders' proofs that still carry remarks, so
   * retention can archive them before clearRemarksForOrders. Call inside a
   * UnitOfWork.
   */
  abstract lockRemarksForRetention(
    orderIds: string[],
  ): Promise<ProofOfPickup[]>;
  abstract clearRemarksForOrders(ids: string[]): Promise<void>;
}
