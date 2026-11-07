import { RiderProfile } from '../store/types';

export type CreateRiderProfileInput = {
  profileId: string;
  coverageZone: string[];
  isAvailable?: boolean;
  vehiclePlate?: string;
};

export abstract class RiderProfileRepository {
  abstract anonymize(profileId: string): Promise<void>;
  abstract updateVehiclePlate(
    id: string,
    vehiclePlate: string,
  ): Promise<RiderProfile | undefined>;

  abstract list(): Promise<RiderProfile[]>;
  abstract getById(id: string): Promise<RiderProfile | undefined>;
  abstract getByProfileId(profileId: string): Promise<RiderProfile | undefined>;
  abstract updateAvailability(
    id: string,
    isAvailable: boolean,
  ): Promise<RiderProfile | undefined>;

  /**
   * Creates the rider record that pairs with an already-created profile.
   * Until this existed a rider could only be brought into being by the boot
   * seed script writing raw SQL, which is why the system had exactly one.
   */
  abstract create(input: CreateRiderProfileInput): Promise<RiderProfile>;

  /**
   * Coverage zones drive hub matching in batch generation, and were previously
   * read everywhere and written nowhere — an admin had no way to say which
   * areas a rider serves.
   */
  abstract updateCoverageZone(
    id: string,
    coverageZone: string[],
  ): Promise<RiderProfile | undefined>;
}
