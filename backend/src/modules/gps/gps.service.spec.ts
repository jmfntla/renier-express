import { BadRequestException } from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryRiderLocationRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { philippineDateKey } from '../../common/utils/philippine-time';
import { BatchRepository } from '../../repositories/batch.repository';
import { GpsService } from './gps.service';

describe('GpsService', () => {
  let store: AppStore;
  let service: GpsService;
  let batches: BatchRepository;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryRiderLocationRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        GpsService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(GpsService);
    batches = moduleRef.get(BatchRepository);
  });

  function seedRiderWithDelivery(
    orderStatus: 'out_for_delivery' | 'assigned',
    options: {
      batchDate?: string;
      isConfirmed?: boolean;
      isCompleted?: boolean;
    } = {},
  ) {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;
    const today = philippineDateKey();

    const order = store.createOrder({
      referenceCode: 'RE-20260704-0201',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: today,
      preferredDeliveryDate: today,
      itemDescription: 'Box',
      assignedHub: 'makati',
      currentStatus: orderStatus,
      failedAttemptCount: 0,
    });
    const batch = store.createBatch({
      batchDate: options.batchDate ?? today,
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: options.isConfirmed ?? true,
      isRouteOptimized: false,
      stopCount: 1,
    });
    store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: today,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: options.isCompleted ?? false,
      isPriority: false,
    });

    return { riderUser, riderProfile, batch };
  }

  it('records the rider location while a delivery is out for delivery', async () => {
    const { riderUser, riderProfile } =
      seedRiderWithDelivery('out_for_delivery');

    const location = await service.recordLocation(riderUser, {
      lat: 14.55,
      lng: 121.02,
    });

    expect(location.riderId).toBe(riderProfile.id);
    expect(store.getLatestRiderLocation(riderProfile.id)?.latitude).toBe(14.55);
  });

  it('records the location for an out-for-delivery order on a batch dated another day', async () => {
    const { riderUser, riderProfile } = seedRiderWithDelivery(
      'out_for_delivery',
      { batchDate: '2020-01-01' },
    );

    const location = await service.recordLocation(riderUser, {
      lat: 14.55,
      lng: 121.02,
    });

    expect(location.riderId).toBe(riderProfile.id);
    expect(store.getLatestRiderLocation(riderProfile.id)?.latitude).toBe(14.55);
  });

  it('rejects when the only out-for-delivery stop is on an unconfirmed batch', async () => {
    const { riderUser, riderProfile, batch } = seedRiderWithDelivery(
      'out_for_delivery',
      { isConfirmed: false },
    );
    // Exercise the service's confirmation gate independently of the
    // repositories, which currently filter drafts before returning them.
    jest.spyOn(batches, 'listForRider').mockResolvedValue([batch]);

    await expect(
      service.recordLocation(riderUser, { lat: 14.55, lng: 121.02 }),
    ).rejects.toThrow(BadRequestException);
    expect(store.getLatestRiderLocation(riderProfile.id)).toBeUndefined();
  });

  it('rejects when the out-for-delivery stop is already completed', async () => {
    const { riderUser, riderProfile } = seedRiderWithDelivery(
      'out_for_delivery',
      { isCompleted: true },
    );

    await expect(
      service.recordLocation(riderUser, { lat: 14.55, lng: 121.02 }),
    ).rejects.toThrow(BadRequestException);
    expect(store.getLatestRiderLocation(riderProfile.id)).toBeUndefined();
  });

  describe('the timestamp a fix is stored under', () => {
    // The regression these cover: the rider app sent
    // DateTime.now().toIso8601String(), which in Dart is naive local wall
    // clock. Postgres read it in the server's zone, so a UTC+8 phone stamped
    // its fixes eight hours ahead and they outranked every genuine fix in
    // `ORDER BY recorded_at DESC` until the clock caught up.

    it('ignores a naive local timestamp and stamps the fix with server time', async () => {
      const { riderUser } = seedRiderWithDelivery('out_for_delivery');
      const before = Date.now();

      const location = await service.recordLocation(riderUser, {
        lat: 14.55,
        lng: 121.02,
        // Exactly what an unfixed rider app sends from Manila.
        recordedAt: '2026-09-13T21:55:10.000',
      });

      const stored = new Date(location.recordedAt).getTime();
      expect(stored).toBeGreaterThanOrEqual(before);
      expect(stored).toBeLessThanOrEqual(Date.now());
    });

    it('ignores a timestamp ahead of server time', async () => {
      const { riderUser } = seedRiderWithDelivery('out_for_delivery');
      const before = Date.now();

      const location = await service.recordLocation(riderUser, {
        lat: 14.55,
        lng: 121.02,
        recordedAt: new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString(),
      });

      const stored = new Date(location.recordedAt).getTime();
      expect(stored).toBeGreaterThanOrEqual(before);
      expect(stored).toBeLessThanOrEqual(Date.now());
    });

    it('honours a zoned timestamp from a phone that was briefly offline', async () => {
      const { riderUser } = seedRiderWithDelivery('out_for_delivery');
      const takenAt = new Date(Date.now() - 90 * 1000).toISOString();

      const location = await service.recordLocation(riderUser, {
        lat: 14.55,
        lng: 121.02,
        recordedAt: takenAt,
      });

      expect(location.recordedAt).toBe(takenAt);
    });

    it('accepts a non-UTC offset and normalises it', async () => {
      const { riderUser } = seedRiderWithDelivery('out_for_delivery');
      const takenAt = new Date(Date.now() - 60 * 1000);
      // The same instant written as Philippine wall clock with its offset:
      // the digits read eight hours later, and the +08:00 says so.
      const inManila = new Date(takenAt.getTime() + 8 * 60 * 60 * 1000)
        .toISOString()
        .replace('Z', '+08:00');

      const location = await service.recordLocation(riderUser, {
        lat: 14.55,
        lng: 121.02,
        recordedAt: inManila,
      });

      expect(new Date(location.recordedAt).getTime()).toBe(takenAt.getTime());
    });

    it('ignores an unparseable timestamp rather than failing the fix', async () => {
      const { riderUser } = seedRiderWithDelivery('out_for_delivery');

      const location = await service.recordLocation(riderUser, {
        lat: 14.55,
        lng: 121.02,
        recordedAt: 'not-a-date+05:30',
      });

      expect(Number.isNaN(new Date(location.recordedAt).getTime())).toBe(false);
    });
  });

  it('rejects location recording outside the out-for-delivery status', async () => {
    const { riderUser, riderProfile } = seedRiderWithDelivery('assigned');

    await expect(
      service.recordLocation(riderUser, { lat: 14.55, lng: 121.02 }),
    ).rejects.toThrow(BadRequestException);
    expect(store.getLatestRiderLocation(riderProfile.id)).toBeUndefined();
  });

  it('prunes stale locations but keeps each rider latest fix', async () => {
    const { riderUser, riderProfile } =
      seedRiderWithDelivery('out_for_delivery');
    const oldIso = new Date(Date.now() - 100 * 60 * 60 * 1000).toISOString();
    store.addRiderLocation({
      riderId: riderProfile.id,
      latitude: 14.1,
      longitude: 121.0,
      recordedAt: oldIso,
    });
    store.addRiderLocation({
      riderId: riderProfile.id,
      latitude: 14.2,
      longitude: 121.0,
      recordedAt: new Date(Date.now() - 99 * 60 * 60 * 1000).toISOString(),
    });

    const removed = await service.pruneOldLocations();

    expect(removed).toBe(1);
    const latest = store.getLatestRiderLocation(riderProfile.id);
    expect(latest?.latitude).toBe(14.2);
    expect(riderUser).toBeDefined();
  });
});
