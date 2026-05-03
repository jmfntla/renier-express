import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { BatchService } from './batch.service';
import { RouteService } from '../route/route.service';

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
        inMemoryProfileRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        RouteService,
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

  it('splits a draft batch into a new manual batch', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const orderOne = store.createOrder({
      referenceCode: 'RE-20260423-2001',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000010',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-25',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Box',
      assignedHub: 'makati',
      currentStatus: 'batched',
      failedAttemptCount: 0,
    });
    const orderTwo = store.createOrder({
      referenceCode: 'RE-20260423-2002',
      senderId: member.id,
      recipientName: 'Bea',
      recipientContact: '09170000011',
      pickupAddress: 'C',
      pickupLatitude: 14.55,
      pickupLongitude: 121.01,
      dropoffAddress: 'D',
      dropoffLatitude: 14.61,
      dropoffLongitude: 121.09,
      preferredPickupDate: '2026-04-25',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Envelope',
      assignedHub: 'makati',
      currentStatus: 'batched',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      clusterLabel: 5,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 2,
    });

    const stopOne = store.createStop({
      orderId: orderOne.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: orderOne.dropoffAddress,
      latitude: orderOne.dropoffLatitude,
      longitude: orderOne.dropoffLongitude,
      contactName: orderOne.recipientName,
      contactNumber: orderOne.recipientContact,
      batchId: batch.id,
      assignedHub: orderOne.assignedHub,
      isCompleted: false,
      isPriority: false,
    });
    store.createStop({
      orderId: orderTwo.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: orderTwo.dropoffAddress,
      latitude: orderTwo.dropoffLatitude,
      longitude: orderTwo.dropoffLongitude,
      contactName: orderTwo.recipientName,
      contactNumber: orderTwo.recipientContact,
      batchId: batch.id,
      assignedHub: orderTwo.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    const result = await service.split(batch.id, { stopIds: [stopOne.id] });

    expect(result.newBatch.id).not.toBe(batch.id);
    expect(result.newBatch.stops).toHaveLength(1);
    expect(result.sourceBatch.stops).toHaveLength(1);
    expect(
      store.listBatches().filter((item) => item.batchDate === '2026-04-25'),
    ).toHaveLength(2);
  });

  it('deletes a draft batch and returns orders to confirmed status', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-3001',
      senderId: member.id,
      recipientName: 'Chris',
      recipientContact: '09170000012',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-25',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'batched',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      clusterLabel: 7,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 1,
    });

    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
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

    await service.delete(batch.id);

    expect(store.getBatch(batch.id)).toBeUndefined();
    expect(store.getStop(stop.id)?.batchId).toBeUndefined();
    expect(store.getOrder(order.id)?.currentStatus).toBe('confirmed');
  });

  it('discards generated draft batches for a date and restores pending orders', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-4001',
      senderId: member.id,
      recipientName: 'Dana',
      recipientContact: '09170000013',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-25',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'batched',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      clusterLabel: 9,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 1,
    });

    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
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

    const result = await service.discardDrafts({ date: '2026-04-25' });

    expect(result.deletedBatchIds).toContain(batch.id);
    expect(result.deletedBatchCount).toBe(1);
    expect(store.getBatch(batch.id)).toBeUndefined();
    expect(store.getStop(stop.id)?.batchId).toBeUndefined();
    expect(store.getOrder(order.id)?.currentStatus).toBe('confirmed');
  });
});
