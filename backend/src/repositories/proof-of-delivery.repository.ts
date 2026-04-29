import { ProofOfDelivery } from '../store/types';

export type CreateProofOfDeliveryInput = Omit<
  ProofOfDelivery,
  'id' | 'createdAt'
>;

export abstract class ProofOfDeliveryRepository {
  abstract getForOrder(orderId: string): Promise<ProofOfDelivery | undefined>;
  abstract create(input: CreateProofOfDeliveryInput): Promise<ProofOfDelivery>;
}
