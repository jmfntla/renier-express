import { RiderLocation } from '../store/types';

export type CreateRiderLocationInput = Omit<
  RiderLocation,
  'id' | 'createdAt'
>;

export abstract class RiderLocationRepository {
  abstract create(input: CreateRiderLocationInput): Promise<RiderLocation>;
  abstract getLatest(riderId: string): Promise<RiderLocation | undefined>;
  abstract listForRider(riderId: string): Promise<RiderLocation[]>;
}
