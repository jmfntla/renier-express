import { BadRequestException, ConflictException } from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRiderLocationRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import { IntradayService } from './intraday.service';

describe('IntradayService', () => {
  let store: AppStore;
  let service: IntradayService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryOrderStatusHistoryRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryRiderLocationRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        { provide: RouteService, useValue: { optimize: jest.fn() } },
        IntradayService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(IntradayService);
  });

  function createPendingInsertion(expiresAt: string) {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const today = philippineDateKey();
    return store.createOrder({
      referenceCode: 'RE-20260704-0001',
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
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
      intradayExpiresAt: expiresAt,
    });
  }

  function createEligibleRider() {
    const rider = store.listRiderProfiles()[0];
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.id === rider.profileId)!;
    const batch = store.createBatch({
      batchDate: philippineDateKey(),
      assignedHub: 'makati',
      assignedRiderId: rider.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 0,
    });
    store.addRiderLocation({
      riderId: rider.id,
      latitude: 14.55,
      longitude: 121.045,
      recordedAt: new Date().toISOString(),
    });
    return { riderUser, batch };
  }

  it('keeps a future delivery separate from an accepted same-day pickup', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const { riderUser, batch } = createEligibleRider();
    const deliveryDate = addDaysToDateKey(philippineDateKey(), 2);

    const result = await service.createIntraday(member, {
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.045,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.05,
      preferredDeliveryDate: `${deliveryDate}T00:00:00.000Z`,
      itemDescription: 'Box',
    });

    expect(result.order.preferredPickupDate).toBe(philippineDateKey());
    expect(result.order.preferredDeliveryDate).toBe(deliveryDate);

    await service.acceptInsertion(batch.id, result.order.id, riderUser);

    const stops = store
      .listStops()
      .filter((stop) => stop.orderId === result.order.id);
    const pickup = stops.find((stop) => stop.type === 'pickup')!;
    const delivery = stops.find((stop) => stop.type === 'delivery')!;
    expect(pickup.scheduledDate).toBe(philippineDateKey());
    expect(pickup.batchId).toBe(batch.id);
    expect(delivery.scheduledDate).toBe(deliveryDate);
    expect(delivery.batchId).toBeUndefined();
    expect(store.getBatch(batch.id)!.stopCount).toBe(1);
  });

  it('gives each accepted stop its own contact', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const { riderUser, batch } = createEligibleRider();

    const result = await service.createIntraday(member, {
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.045,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.05,
      preferredDeliveryDate: `${philippineDateKey()}T00:00:00.000Z`,
      itemDescription: 'Box',
    });

    await service.acceptInsertion(batch.id, result.order.id, riderUser);

    const stops = store
      .listStops()
      .filter((stop) => stop.orderId === result.order.id);
    const pickup = stops.find((stop) => stop.type === 'pickup')!;
    const delivery = stops.find((stop) => stop.type === 'delivery')!;

    // The rider meets the sender at the pickup and the recipient at the
    // delivery. Writing the recipient onto both is what left the apps unable
    // to tell one leg from the other.
    expect(pickup.contactName).toBe(member.fullName);
    expect(pickup.contactNumber).toBe(member.contactNumber);
    expect(delivery.contactName).toBe('Ana');
    expect(delivery.contactNumber).toBe('09170000009');
    expect(pickup.contactName).not.toBe(delivery.contactName);
  });

  it('rejects an intraday delivery date in the past', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const yesterday = addDaysToDateKey(philippineDateKey(), -1);

    await expect(
      service.createIntraday(member, {
        recipientName: 'Ana',
        recipientContact: '09170000009',
        pickupAddress: 'Makati pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.045,
        dropoffAddress: 'Makati delivery',
        dropoffLatitude: 14.56,
        dropoffLongitude: 121.05,
        preferredDeliveryDate: `${yesterday}T00:00:00.000Z`,
        itemDescription: 'Box',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('auto-declines overdue insertions and queues them for the next day', async () => {
    const order = createPendingInsertion(
      new Date(Date.now() - 60_000).toISOString(),
    );

    const expiredCount = await service.expireOverdueInsertions();

    expect(expiredCount).toBe(1);
    const updated = store.getOrder(order.id)!;
    const tomorrow = addDaysToDateKey(philippineDateKey(), 1);
    expect(updated.currentStatus).toBe('confirmed');
    expect(updated.preferredPickupDate).toBe(tomorrow);
    expect(updated.preferredDeliveryDate).toBe(tomorrow);
    expect(updated.intradayExpiresAt).toBeUndefined();
    expect(store.listNotifications(order.senderId).at(-1)?.title).toBe(
      'Pickup rescheduled',
    );
  });

  it('leaves pending insertions untouched before the deadline', async () => {
    const order = createPendingInsertion(
      new Date(Date.now() + 5 * 60_000).toISOString(),
    );

    const expiredCount = await service.expireOverdueInsertions();

    expect(expiredCount).toBe(0);
    expect(store.getOrder(order.id)!.currentStatus).toBe('order_placed');
  });

  it('rejects a rider accept after the response deadline', async () => {
    const order = createPendingInsertion(
      new Date(Date.now() - 60_000).toISOString(),
    );
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;
    const batch = store.createBatch({
      batchDate: philippineDateKey(),
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 0,
    });

    await expect(
      service.acceptInsertion(batch.id, order.id, riderUser),
    ).rejects.toThrow(ConflictException);

    const updated = store.getOrder(order.id)!;
    expect(updated.currentStatus).toBe('confirmed');
    expect(updated.preferredDeliveryDate).toBe(
      addDaysToDateKey(philippineDateKey(), 1),
    );
  });
});
