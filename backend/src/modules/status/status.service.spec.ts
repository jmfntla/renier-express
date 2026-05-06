import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryNotificationRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { StatusService } from './status.service';

describe('StatusService', () => {
  let store: AppStore;
  let service: StatusService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        AppStore,
        inMemoryNotificationRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryOrderStatusHistoryRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        StatusService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(StatusService);
  });

  it('allows a valid transition', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0001',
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
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });

    const updated = await service.update(order.id, admin, {
      toStatus: 'batched',
    });
    expect(updated.currentStatus).toBe('batched');
  });

  it('increments failure count when failed attempt is recorded', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0002',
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
      currentStatus: 'out_for_delivery',
      failedAttemptCount: 0,
    });

    const updated = await service.update(order.id, rider, {
      toStatus: 'failed_attempt',
    });
    expect(updated.currentStatus).toBe('failed_attempt');
    expect(updated.failedAttemptCount).toBe(1);
    expect(store.listNotifications(member.id).at(-1)?.title).toBe(
      'Delivery attempt failed',
    );
  });

  it('marks every delivery order in the same batch as out for delivery', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const firstDeliveryOrder = store.createOrder({
      referenceCode: 'RE-20260423-0003',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000011',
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
      currentStatus: 'arrived_at_hub',
      failedAttemptCount: 0,
    });
    const secondDeliveryOrder = store.createOrder({
      referenceCode: 'RE-20260423-0004',
      senderId: member.id,
      recipientName: 'Ben',
      recipientContact: '09170000012',
      pickupAddress: 'C',
      pickupLatitude: 14.55,
      pickupLongitude: 121.02,
      dropoffAddress: 'D',
      dropoffLatitude: 14.61,
      dropoffLongitude: 121.08,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });
    const pickupOrder = store.createOrder({
      referenceCode: 'RE-20260423-0005',
      senderId: member.id,
      recipientName: 'Cara',
      recipientContact: '09170000013',
      pickupAddress: 'E',
      pickupLatitude: 14.57,
      pickupLongitude: 121.03,
      dropoffAddress: 'F',
      dropoffLatitude: 14.62,
      dropoffLongitude: 121.09,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-26',
      itemDescription: 'Documents',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 3,
    });

    store.createStop({
      orderId: firstDeliveryOrder.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: firstDeliveryOrder.dropoffAddress,
      latitude: firstDeliveryOrder.dropoffLatitude,
      longitude: firstDeliveryOrder.dropoffLongitude,
      contactName: firstDeliveryOrder.recipientName,
      contactNumber: firstDeliveryOrder.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });
    store.createStop({
      orderId: secondDeliveryOrder.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: secondDeliveryOrder.dropoffAddress,
      latitude: secondDeliveryOrder.dropoffLatitude,
      longitude: secondDeliveryOrder.dropoffLongitude,
      contactName: secondDeliveryOrder.recipientName,
      contactNumber: secondDeliveryOrder.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });
    store.createStop({
      orderId: pickupOrder.id,
      type: 'pickup',
      scheduledDate: '2026-04-25',
      address: pickupOrder.pickupAddress,
      latitude: pickupOrder.pickupLatitude,
      longitude: pickupOrder.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000014',
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const updated = await service.update(firstDeliveryOrder.id, riderUser, {
      toStatus: 'out_for_delivery',
    });

    expect(updated.currentStatus).toBe('out_for_delivery');
    expect(store.getOrder(firstDeliveryOrder.id)?.currentStatus).toBe(
      'out_for_delivery',
    );
    expect(store.getOrder(secondDeliveryOrder.id)?.currentStatus).toBe(
      'out_for_delivery',
    );
    expect(store.getOrder(pickupOrder.id)?.currentStatus).toBe('assigned');
  });
});
