import { RiderProfile } from '../store/types';

export abstract class RiderProfileRepository {
  abstract list(): Promise<RiderProfile[]>;
  abstract getById(id: string): Promise<RiderProfile | undefined>;
  abstract getByProfileId(profileId: string): Promise<RiderProfile | undefined>;
  abstract updateAvailability(id: string, isAvailable: boolean): Promise<RiderProfile | undefined>;
}
