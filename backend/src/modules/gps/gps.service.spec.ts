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
import { GpsService } from './gps.service';

describe('GpsService', () => {
  let store: AppStore;
  let service: GpsService;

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
  });

  function seedRiderWithDelivery(orderStatus: 'out_for_delivery' | 'assigned') {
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
      batchDate: today,
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: true,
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
      isCompleted: false,
      isPriority: false,
    });

    return { riderUser, riderProfile };
  }

  it('records the rider location while a delivery is out for delivery', async () => {
    const { riderUser, riderProfile } = seedRiderWithDelivery(
      'out_for_delivery',
    );

    const location = await service.recordLocation(riderUser, {
      lat: 14.55,
      lng: 121.02,
    });

    expect(location.riderId).toBe(riderProfile.id);
    expect(store.getLatestRiderLocation(riderProfile.id)?.latitude).toBe(
      14.55,
    );
  });

  it('rejects location recording outside the out-for-delivery status', async () => {
    const { riderUser, riderProfile } = seedRiderWithDelivery('assigned');

    await expect(
      service.recordLocation(riderUser, { lat: 14.55, lng: 121.02 }),
    ).rejects.toThrow(BadRequestException);
    expect(store.getLatestRiderLocation(riderProfile.id)).toBeUndefined();
  });

  it('prunes stale locations but keeps each rider latest fix', async () => {
    const { riderUser, riderProfile } = seedRiderWithDelivery(
      'out_for_delivery',
    );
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
      recordedAt: new Date(
        Date.now() - 99 * 60 * 60 * 1000,
      ).toISOString(),
    });

    const removed = await service.pruneOldLocations();

    expect(removed).toBe(1);
    const latest = store.getLatestRiderLocation(riderProfile.id);
    expect(latest?.latitude).toBe(14.2);
    expect(riderUser).toBeDefined();
  });
});
