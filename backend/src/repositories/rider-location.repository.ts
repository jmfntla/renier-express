import { RiderLocation } from '../store/types';

export type CreateRiderLocationInput = Omit<
  RiderLocation,
  'id' | 'createdAt'
>;

export abstract class RiderLocationRepository {
  abstract create(input: CreateRiderLocationInput): Promise<RiderLocation>;
  abstract getLatest(riderId: string): Promise<RiderLocation | undefined>;
  abstract listForRider(riderId: string): Promise<RiderLocation[]>;
  /**
   * Deletes location rows recorded before the cutoff while always keeping
   * each rider's most recent fix (used for last-known-position lookups).
   * Returns the number of rows removed.
   */
  abstract pruneOlderThan(cutoffIso: string): Promise<number>;
}
