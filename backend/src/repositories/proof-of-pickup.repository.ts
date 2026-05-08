import { ProofOfPickup } from '../store/types';

export type CreateProofOfPickupInput = Omit<ProofOfPickup, 'id' | 'createdAt'>;

export abstract class ProofOfPickupRepository {
  abstract getForOrder(orderId: string): Promise<ProofOfPickup | undefined>;
  abstract create(input: CreateProofOfPickupInput): Promise<ProofOfPickup>;
}
