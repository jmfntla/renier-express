import { Remittance } from '../store/types';

export type CreateRemittanceInput = Omit<Remittance, 'id' | 'createdAt'>;

export abstract class RemittanceRepository {
  abstract create(input: CreateRemittanceInput): Promise<Remittance>;
  abstract listForRider(riderId: string): Promise<Remittance[]>;
  /** Total cash handed in, per rider id. */
  abstract totalsByRider(): Promise<Record<string, number>>;
}
