import { Injectable } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { RiderProfile } from '../store/types';
import {
  CreateRiderProfileInput,
  RiderProfileRepository,
} from './rider-profile.repository';

@Injectable()
export class InMemoryRiderProfileRepository extends RiderProfileRepository {
  async anonymize(profileId: string): Promise<void> {
    const rider = await this.getByProfileId(profileId);
    if (rider) {
      rider.vehiclePlate = undefined;
      rider.availabilityUpdatedAt = undefined;
      rider.isAvailable = false;
      rider.updatedAt = new Date().toISOString();
    }
  }

  constructor(private readonly store: AppStore) {
    super();
  }

  updateVehiclePlate(
    id: string,
    vehiclePlate: string,
  ): Promise<RiderProfile | undefined> {
    return Promise.resolve(
      this.store.updateRiderVehiclePlate(id, vehiclePlate),
    );
  }

  list(): Promise<RiderProfile[]> {
    return Promise.resolve(this.store.listRiderProfiles());
  }

  getById(id: string): Promise<RiderProfile | undefined> {
    return Promise.resolve(this.store.getRiderProfile(id));
  }

  getByProfileId(profileId: string): Promise<RiderProfile | undefined> {
    return Promise.resolve(this.store.getRiderByProfileId(profileId));
  }

  updateAvailability(
    id: string,
    isAvailable: boolean,
  ): Promise<RiderProfile | undefined> {
    return Promise.resolve(this.store.updateRiderAvailability(id, isAvailable));
  }

  create(input: CreateRiderProfileInput): Promise<RiderProfile> {
    return Promise.resolve(this.store.createRiderProfile(input));
  }

  updateCoverageZone(
    id: string,
    coverageZone: string[],
  ): Promise<RiderProfile | undefined> {
    return Promise.resolve(
      this.store.updateRiderCoverageZone(id, coverageZone),
    );
  }
}
