import { Injectable, NotFoundException } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { AddressDto } from './dto/address.dto';

@Injectable()
export class AddressService {
  constructor(private readonly store: AppStore) {}

  list(user: Profile) {
    return this.store.listAddresses(user.id);
  }

  create(user: Profile, dto: AddressDto) {
    return this.store.createAddress({
      profileId: user.id,
      label: dto.label,
      formattedAddress: dto.formattedAddress,
      latitude: dto.latitude,
      longitude: dto.longitude,
      placeId: dto.placeId,
      notes: dto.notes,
      isDefault: dto.isDefault ?? false,
    });
  }

  update(user: Profile, addressId: string, dto: AddressDto) {
    const address = this.store.getAddress(addressId);
    if (!address || address.profileId !== user.id) {
      throw new NotFoundException('Address not found');
    }

    return this.store.saveAddress({
      ...address,
      label: dto.label,
      formattedAddress: dto.formattedAddress,
      latitude: dto.latitude,
      longitude: dto.longitude,
      placeId: dto.placeId,
      notes: dto.notes,
      isDefault: dto.isDefault ?? false,
    });
  }

  delete(user: Profile, addressId: string) {
    const address = this.store.getAddress(addressId);
    if (!address || address.profileId !== user.id) {
      throw new NotFoundException('Address not found');
    }
    this.store.deleteAddress(addressId);
    return { deleted: true };
  }
}
