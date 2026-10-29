import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryNotificationRepositoryProvider,
  logMailServiceProvider,
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryProofOfDeliveryRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
  inMemoryUnitOfWorkProvider,
} from '../../repositories/testing';
import { SettingsService } from '../settings/settings.service';
import { PodService } from './pod.service';
import { AiService } from '../ai/ai.service';

describe('PodService', () => {
  let store: AppStore;
  let service: PodService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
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
        logMailServiceProvider,
        {
          provide: AiService,
          useValue: { maybeRetrainOnDataGrowth: jest.fn() },
        },
        inMemoryUnitOfWorkProvider,
        SettingsService,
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

  it('records a labeled XGBoost training row when a delivery is completed', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-9010',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'A',
      pickupLatitude: 14.55,
      pickupLongitude: 121.02,
      dropoffAddress: 'B',
      dropoffLatitude: 14.62,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Box',
      assignedHub: 'makati',
      currentStatus: 'out_for_delivery',
      failedAttemptCount: 0,
    });

    // Backdate the dispatch entry so the duration label is a real elapsed time.
    const ofd = store.addOrderHistory({
      orderId: order.id,
      toStatus: 'out_for_delivery',
      changedBy: riderUser.id,
    });
    ofd.createdAt = new Date(Date.now() - 35 * 60 * 1000).toISOString();

    const batch = store.createBatch({
      batchDate: order.preferredDeliveryDate,
      assignedHub: 'makati',
      assignedRiderId: store.getRiderByProfileId(riderUser.id)!.id,
      clusterLabel: 3,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 2,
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
      batchId: batch.id,
      routeSequenceIndex: 0,
    });

    // A second stop in the same batch so batchSize resolves to 2.
    store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: 'C',
      latitude: 14.63,
      longitude: 121.11,
      contactName: 'Other',
      contactNumber: '09170000010',
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
      batchId: batch.id,
      routeSequenceIndex: 1,
    });

    await service.create(order.id, riderUser, {
      stopId: stop.id,
      photoPath: `pod-photos/${order.id}/${stop.id}.jpg`,
      signaturePath: `signatures/${order.id}/${stop.id}.png`,
      remarks: 'Delivered to recipient',
      paymentStatus: 'paid',
    });

    // writeTrainingData is fire-and-forget; let the microtask chain drain.
    await new Promise((resolve) => setImmediate(resolve));

    const row = store
      .listAiTrainingData()
      .find((entry) => entry.orderId === order.id);
    expect(row).toBeDefined();
    // Label: real out_for_delivery -> delivered elapsed minutes.
    expect(row!.actualDeliveryDurationMinutes).toBe(35);
    // Features assembled from route data.
    expect(row!.distanceKm).toBeGreaterThan(0);
    expect(typeof row!.dayOfWeek).toBe('number');
    expect(typeof row!.hourOfDay).toBe('number');
    expect(row!.areaCluster).toBe(3);
    expect(row!.batchSize).toBe(2);
    expect(row!.stopSequencePosition).toBe(0);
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

    const podArgs = {
      stopId: stop.id,
      photoPath: `pod-photos/${order.id}/${stop.id}.jpg`,
      signaturePath: `signatures/${order.id}/${stop.id}.png`,
      remarks: 'Delivered but recipient short-paid',
      paymentStatus: 'paid' as const,
      amountCollected: 1400,
    };

    // A shortfall now has to be explained before it is accepted — an
    // unexplained short payment used to be recorded silently.
    await expect(service.create(order.id, riderUser, podArgs)).rejects.toThrow(
      /shortfall/i,
    );

    // And collecting more than the order is worth is refused outright.
    await expect(
      service.create(order.id, riderUser, {
        ...podArgs,
        amountCollected: 2100,
      }),
    ).rejects.toThrow(/more than/i);

    await service.create(order.id, riderUser, {
      ...podArgs,
      collectionShortfallReason: 'Recipient short on cash, sender to settle',
    });

    expect(
      store
        .listNotifications(admin.id)
        .some((notification) => notification.title === 'Payment discrepancy'),
    ).toBe(true);
  });
});
