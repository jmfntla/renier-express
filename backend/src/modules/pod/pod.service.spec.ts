import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryNotificationRepositoryProvider,
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryProofOfDeliveryRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { PodService } from './pod.service';

describe('PodService', () => {
  let store: AppStore;
  let service: PodService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        AppStore,
        inMemoryAiTrainingDataRepositoryProvider,
        inMemoryBatchRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryOrderStatusHistoryRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryProofOfDeliveryRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        PodService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(PodService);
  });

  it('captures POD using storage paths and completes the delivery', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-9001',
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
      paymentOnDelivery: true,
      codAmount: 1500,
      deliveryFeeAmount: 100,
      totalCollectionAmount: 1600,
    });

    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    const result = await service.create(order.id, riderUser, {
      stopId: stop.id,
      photoPath: `pod-photos/${order.id}/${stop.id}.jpg`,
      signaturePath: `signatures/${order.id}/${stop.id}.png`,
      remarks: 'Delivered to recipient',
      paymentStatus: 'paid',
      amountCollected: 1600,
    });

    expect(result.pod.riderId).toBe(riderProfile.id);
    expect(result.pod.photoPath).toContain('pod-photos/');
    expect(result.pod.signaturePath).toContain('signatures/');
    expect(result.pod.amountCollected).toBe(1600);
    expect(result.order?.currentStatus).toBe('delivered');
    expect(store.getStop(stop.id)?.isCompleted).toBe(true);
    expect(store.listNotifications(member.id).at(-1)?.title).toBe(
      'Delivery completed',
    );
    expect(
      store
        .listNotifications(admin.id)
        .some((notification) => notification.title === 'Payment discrepancy'),
    ).toBe(false);
  });

  it('continues delivery completion when a previous attempt already created POD', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-9002',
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
      paymentOnDelivery: true,
      codAmount: 1500,
      deliveryFeeAmount: 100,
      totalCollectionAmount: 1600,
    });

    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    const existingPod = store.createProofOfDelivery({
      orderId: order.id,
      stopId: stop.id,
      riderId: store.getRiderByProfileId(riderUser.id)!.id,
      photoPath: `pod-photos/${order.id}/${stop.id}.jpg`,
      signaturePath: `signatures/${order.id}/${stop.id}.png`,
      remarks: 'Previous attempt inserted POD',
      paymentStatus: 'paid',
      amountCollected: 1600,
      capturedAt: new Date().toISOString(),
    });

    const result = await service.create(order.id, riderUser, {
      stopId: stop.id,
      photoPath: existingPod.photoPath,
      signaturePath: existingPod.signaturePath,
      remarks: 'Retry complete',
      paymentStatus: 'paid',
      amountCollected: 1600,
    });

    expect(result.pod.id).toBe(existingPod.id);
    expect(result.order?.currentStatus).toBe('delivered');
    expect(store.getStop(stop.id)?.isCompleted).toBe(true);
  });

  it('alerts admin when COD was delivered without full collection', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-9003',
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
      paymentOnDelivery: true,
      codAmount: 1500,
      deliveryFeeAmount: 100,
      totalCollectionAmount: 1600,
    });

    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    await service.create(order.id, riderUser, {
      stopId: stop.id,
      photoPath: `pod-photos/${order.id}/${stop.id}.jpg`,
      signaturePath: `signatures/${order.id}/${stop.id}.png`,
      remarks: 'Delivered but recipient short-paid',
      paymentStatus: 'paid',
      amountCollected: 1400,
    });

    expect(
      store
        .listNotifications(admin.id)
        .some((notification) => notification.title === 'Payment discrepancy'),
    ).toBe(true);
  });
});
