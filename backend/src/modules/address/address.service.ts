import { Injectable, NotFoundException } from '@nestjs/common';
import { AddressRepository } from '../../repositories/address.repository';
import { Profile } from '../../store/types';
import { AddressDto } from './dto/address.dto';

@Injectable()
export class AddressService {
  constructor(private readonly addresses: AddressRepository) {}

  list(user: Profile) {
    return this.addresses.listForProfile(user.id);
  }

  create(user: Profile, dto: AddressDto) {
    return this.addresses.create({
      profileId: user.id,
      label: dto.label,
      formattedAddress: dto.formattedAddress,
      latitude: dto.latitude,
      longitude: dto.longitude,
      placeId: dto.placeId,
      notes: dto.notes,
      isDefault: dto.isDefault ?? false,
      personName: dto.personName,
      contactNumber: dto.contactNumber,
      addressType: dto.addressType,
    });
  }

  async update(user: Profile, addressId: string, dto: AddressDto) {
    const address = await this.addresses.getById(addressId);
    if (!address || address.profileId !== user.id) {
      throw new NotFoundException('Address not found');
    }

    return this.addresses.update(addressId, {
      label: dto.label,
      formattedAddress: dto.formattedAddress,
      latitude: dto.latitude,
      longitude: dto.longitude,
      placeId: dto.placeId,
      notes: dto.notes,
      isDefault: dto.isDefault ?? false,
      personName: dto.personName,
      contactNumber: dto.contactNumber,
      addressType: dto.addressType,
    });
  }

  async delete(user: Profile, addressId: string) {
    const address = await this.addresses.getById(addressId);
    if (!address || address.profileId !== user.id) {
      throw new NotFoundException('Address not found');
    }
    await this.addresses.delete(addressId);
    return { deleted: true };
  }
}
