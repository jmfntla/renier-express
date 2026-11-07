import { Address } from '../store/types';

export type CreateAddressInput = Omit<Address, 'id' | 'createdAt'>;

export type UpdateAddressInput = Partial<
  Omit<Address, 'id' | 'profileId' | 'createdAt'>
>;

export abstract class AddressRepository {
  abstract deleteForProfile(profileId: string): Promise<void>;
  abstract listForProfile(profileId: string): Promise<Address[]>;
  abstract getById(id: string): Promise<Address | undefined>;
  abstract create(input: CreateAddressInput): Promise<Address>;
  abstract update(id: string, patch: UpdateAddressInput): Promise<Address>;
  abstract delete(id: string): Promise<boolean>;
}
