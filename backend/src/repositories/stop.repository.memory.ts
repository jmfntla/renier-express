import { Injectable, NotFoundException } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { Stop } from '../store/types';
import {
  CreateStopInput,
  StopRepository,
  UpdateStopInput,
} from './stop.repository';

@Injectable()
export class InMemoryStopRepository extends StopRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  list(): Promise<Stop[]> {
    return Promise.resolve(this.store.listStops());
  }

  listCompletedForRider(
    riderId: string,
    range?: { from?: string; to?: string },
  ): Promise<Stop[]> {
    return Promise.resolve(
      this.store.listStops().filter((stop) => {
        if (!stop.isCompleted || stop.completedByRiderId !== riderId) {
          return false;
        }
        const day = stop.completedAt?.slice(0, 10);
        if (range?.from && (!day || day < range.from)) return false;
        if (range?.to && (!day || day > range.to)) return false;
        return true;
      }),
    );
  }

  listForOrder(orderId: string): Promise<Stop[]> {
    return Promise.resolve(
      this.store.listStops().filter((stop) => stop.orderId === orderId),
    );
  }

  getById(id: string): Promise<Stop | undefined> {
    return Promise.resolve(this.store.getStop(id));
  }

  create(input: CreateStopInput): Promise<Stop> {
    return Promise.resolve(this.store.createStop(withRequestTestRunId(input)));
  }

  update(id: string, patch: UpdateStopInput): Promise<Stop> {
    const stop = this.store.getStop(id);
    if (!stop) {
      throw new NotFoundException('Stop not found');
    }
    const updated: Stop = {
      ...stop,
      ...patch,
      batchId:
        patch.batchId === null ? undefined : (patch.batchId ?? stop.batchId),
      completedAt:
        patch.completedAt === null
          ? undefined
          : (patch.completedAt ?? stop.completedAt),
      riderRemarks:
        patch.riderRemarks === null
          ? undefined
          : (patch.riderRemarks ?? stop.riderRemarks),
      routeSequenceIndex:
        patch.routeSequenceIndex === null
          ? undefined
          : (patch.routeSequenceIndex ?? stop.routeSequenceIndex),
      timeWindowPreference:
        patch.timeWindowPreference === null
          ? undefined
          : (patch.timeWindowPreference ?? stop.timeWindowPreference),
    };
    return Promise.resolve(this.store.saveStop(updated));
  }

  lockForRetention(orderIds: string[]): Promise<Stop[]> {
    return Promise.resolve(
      this.store
        .listStops()
        .filter((row) => orderIds.includes(row.orderId))
        .map((row) => ({ ...row })),
    );
  }

  anonymizeForOrders(ids: string[]): Promise<void> {
    this.store.anonymizeStopsForRetention(ids);
    return Promise.resolve();
  }
}
