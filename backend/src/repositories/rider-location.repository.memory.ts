import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { RiderLocation } from '../store/types';
import {
  CreateRiderLocationInput,
  RiderLocationRepository,
} from './rider-location.repository';

@Injectable()
export class InMemoryRiderLocationRepository extends RiderLocationRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateRiderLocationInput): Promise<RiderLocation> {
    return Promise.resolve(
      this.store.addRiderLocation(withRequestTestRunId(input)),
    );
  }

  getLatest(riderId: string): Promise<RiderLocation | undefined> {
    return Promise.resolve(this.store.getLatestRiderLocation(riderId));
  }

  listForRider(riderId: string): Promise<RiderLocation[]> {
    return Promise.resolve(this.store.listRiderLocations(riderId));
  }

  pruneOlderThan(cutoffIso: string): Promise<number> {
    return Promise.resolve(this.store.pruneRiderLocations(cutoffIso));
  }
}
