import { Injectable, NotFoundException } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { Address } from '../store/types';
import {
  AddressRepository,
  CreateAddressInput,
  UpdateAddressInput,
} from './address.repository';

@Injectable()
export class InMemoryAddressRepository extends AddressRepository {
  async deleteForProfile(profileId: string): Promise<void> {
    this.store.deleteAddressesForProfile(profileId);
  }

  constructor(private readonly store: AppStore) {
    super();
  }

  listForProfile(profileId: string): Promise<Address[]> {
    return Promise.resolve(this.store.listAddresses(profileId));
  }

  getById(id: string): Promise<Address | undefined> {
    return Promise.resolve(this.store.getAddress(id));
  }

  create(input: CreateAddressInput): Promise<Address> {
    return Promise.resolve(this.store.createAddress(input));
  }

  update(id: string, patch: UpdateAddressInput): Promise<Address> {
    const address = this.store.getAddress(id);
    if (!address) {
      throw new NotFoundException('Address not found');
    }
    return Promise.resolve(this.store.saveAddress({ ...address, ...patch }));
  }

  delete(id: string): Promise<boolean> {
    return Promise.resolve(this.store.deleteAddress(id));
  }
}
