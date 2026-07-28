import { ConflictException } from '@nestjs/common';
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
