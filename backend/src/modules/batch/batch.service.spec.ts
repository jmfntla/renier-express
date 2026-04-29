import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { BatchService } from './batch.service';

describe('BatchService', () => {
  let store: AppStore;
  let service: BatchService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryOrderStatusHistoryRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        BatchService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(BatchService);
  });

  it('notifies the rider and sender when a batch is assigned and confirmed', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-1001',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Box',
      assignedHub: 'makati',
      currentStatus: 'batched',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      clusterLabel: 1,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 1,
    });

    store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      batchId: batch.id,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    await service.update(batch.id, {
      assignedRiderId: riderProfile.id,
      isConfirmed: true,
    });

    expect(
      store.listNotifications(riderUser.id).map((item) => item.title),
    ).toEqual(expect.arrayContaining(['Batch assigned', 'Batch confirmed']));
    expect(store.listNotifications(member.id).at(-1)?.title).toBe(
      'Order assigned to batch',
    );
  });
});
