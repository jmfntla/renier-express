import { ProfileRepository } from '../../repositories/profile.repository';
import { orderInput } from '../../../test/postgres/harness';
import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import { SettingsService } from '../settings/settings.service';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  logMailServiceProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
  inMemoryProofOfPickupRepositoryProvider,
} from '../../repositories/testing';
import { AiService } from '../ai/ai.service';
import { StatusService } from './status.service';

describe('StatusService', () => {
  let store: AppStore;
  let service: StatusService;
  let profiles: ProfileRepository;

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
        inMemoryProofOfPickupRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        logMailServiceProvider,
        SettingsService,
        {
          provide: AiService,
          useValue: {
            computeAndStoreEta: jest.fn().mockResolvedValue(undefined),
          },
        },
        StatusService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(StatusService);
    profiles = moduleRef.get(ProfileRepository);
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

  it('automatically returns the order to sender on the third failed attempt', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0099',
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
      failedAttemptCount: 2,
    });

    const updated = await service.update(order.id, rider, {
      toStatus: 'failed_attempt',
    });

    expect(updated.currentStatus).toBe('returned_to_sender');
    expect(updated.failedAttemptCount).toBe(3);
    expect(store.listNotifications(member.id).at(-1)?.title).toBe(
      'Returning to sender',
    );
  });

  it('keeps the order in failed_attempt below the 3-attempt threshold', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0100',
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
      failedAttemptCount: 1,
    });

    const updated = await service.update(order.id, rider, {
      toStatus: 'failed_attempt',
    });

    expect(updated.currentStatus).toBe('failed_attempt');
    expect(updated.failedAttemptCount).toBe(2);
  });

  it('marks only the selected delivery order as out for delivery', async () => {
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
      'assigned',
    );
    expect(store.getOrder(pickupOrder.id)?.currentStatus).toBe('assigned');
  });

  it('completes the pickup stop as soon as the rider marks it picked up', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0006',
      senderId: member.id,
      recipientName: 'Dana',
      recipientContact: '09170000015',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'out_for_pickup',
      failedAttemptCount: 0,
    });
    const pickupStop = store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2026-04-24',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000016',
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });
    store.createProofOfPickup({
      orderId: order.id,
      stopId: pickupStop.id,
      riderId: store.getRiderByProfileId(rider.id)!.id,
      photoPath: `pickup-photos/${order.id}/${pickupStop.id}.jpg`,
      remarks: 'Photo captured at pickup',
      capturedAt: new Date().toISOString(),
    });

    const updated = await service.update(order.id, rider, {
      toStatus: 'picked_up',
      remarks: 'Collected from sender',
    });

    expect(updated.currentStatus).toBe('in_transit');
    expect(store.getStop(pickupStop.id)?.isCompleted).toBe(true);
    expect(store.getStop(pickupStop.id)?.completedAt).toBeTruthy();
  });

  it('rejects picked up status when proof of pickup is missing', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0006A',
      senderId: member.id,
      recipientName: 'Dana',
      recipientContact: '09170000015',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'out_for_pickup',
      failedAttemptCount: 0,
    });
    store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2026-04-24',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000016',
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    await expect(
      service.update(order.id, rider, {
        toStatus: 'picked_up',
      }),
    ).rejects.toThrow(
      'Submit proof of pickup before marking this stop as picked up',
    );
  });

  it('marks all picked-up orders in a batch as arrived at hub in one action', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const firstOrder = store.createOrder({
      referenceCode: 'RE-20260423-0007',
      senderId: member.id,
      recipientName: 'Eli',
      recipientContact: '09170000017',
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
      currentStatus: 'in_transit',
      failedAttemptCount: 0,
    });
    const secondOrder = store.createOrder({
      referenceCode: 'RE-20260423-0008',
      senderId: member.id,
      recipientName: 'Faye',
      recipientContact: '09170000018',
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
      currentStatus: 'picked_up',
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
      stopCount: 4,
    });

    store.createStop({
      orderId: firstOrder.id,
      type: 'pickup',
      scheduledDate: '2026-04-24',
      address: firstOrder.pickupAddress,
      latitude: firstOrder.pickupLatitude,
      longitude: firstOrder.pickupLongitude,
      contactName: 'Sender A',
      contactNumber: '09170000019',
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: true,
      completedAt: new Date().toISOString(),
      isPriority: false,
    });
    store.createStop({
      orderId: firstOrder.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: firstOrder.dropoffAddress,
      latitude: firstOrder.dropoffLatitude,
      longitude: firstOrder.dropoffLongitude,
      contactName: firstOrder.recipientName,
      contactNumber: firstOrder.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });
    store.createStop({
      orderId: secondOrder.id,
      type: 'pickup',
      scheduledDate: '2026-04-24',
      address: secondOrder.pickupAddress,
      latitude: secondOrder.pickupLatitude,
      longitude: secondOrder.pickupLongitude,
      contactName: 'Sender B',
      contactNumber: '09170000020',
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: true,
      completedAt: new Date().toISOString(),
      isPriority: false,
    });
    store.createStop({
      orderId: secondOrder.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: secondOrder.dropoffAddress,
      latitude: secondOrder.dropoffLatitude,
      longitude: secondOrder.dropoffLongitude,
      contactName: secondOrder.recipientName,
      contactNumber: secondOrder.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const result = await service.markBatchArrivedAtHub(batch.id, riderUser);

    expect(result.updatedCount).toBe(2);
    expect(store.getOrder(firstOrder.id)?.currentStatus).toBe('arrived_at_hub');
    expect(store.getOrder(secondOrder.id)?.currentStatus).toBe(
      'arrived_at_hub',
    );
  });
  // F40: `assigned -> out_for_delivery` skips the pickup step entirely, so the
  // pickup stop used to stay open forever. Batch counters kept it in
  // "remaining" and the rider's stop screen had no action to offer for it.
  it('closes an outstanding pickup stop when the order skips straight to out for delivery', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0010',
      senderId: member.id,
      recipientName: 'Elle',
      recipientContact: '09170000017',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });
    const pickupStop = store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2026-04-24',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000018',
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    await service.update(order.id, rider, {
      toStatus: 'out_for_delivery',
      remarks: 'Heading to the recipient',
    });

    const stored = store.getStop(pickupStop.id);
    expect(stored?.isCompleted).toBe(true);
    expect(stored?.completedAt).toBeTruthy();
    // The rider's remark belongs to the delivery leg they were working on,
    // not to a pickup stop closed by inference.
    expect(stored?.riderRemarks).not.toBe('Heading to the recipient');
    expect(stored?.riderRemarks).toContain('Closed automatically');
  });

  it('keeps a rider remark already on the pickup stop when closing it by inference', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const order = store.createOrder({
      referenceCode: 'RE-20260423-0011',
      senderId: member.id,
      recipientName: 'Fay',
      recipientContact: '09170000019',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });
    const pickupStop = store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2026-04-24',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000020',
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
      riderRemarks: 'Parcel handed over at the gate',
    });

    await service.update(order.id, rider, { toStatus: 'out_for_delivery' });

    expect(store.getStop(pickupStop.id)?.riderRemarks).toBe(
      'Parcel handed over at the gate',
    );
  });
  it.each(['failed_attempt', 'rescheduled', 'returned_to_sender'] as const)(
    'sends %s alerts to the next eligible admin when the newest is deleted',
    async (toStatus) => {
      const next = store.listProfiles().find((p) => p.role === 'admin')!;
      const input = {
        role: 'admin' as const,
        fullName: 'New admin',
        contactNumber: '',
        password: 'secret',
        registrationStatus: 'approved' as const,
        isActive: true,
      };
      const deleted = store.createProfile({
        ...input,
        email: 'deleted-admin@example.test',
        deletedAt: '2030-01-01T00:00:00Z',
      });
      const suspended = store.createProfile({
        ...input,
        email: 'suspended-admin@example.test',
        isActive: false,
      });
      const pending = store.createProfile({
        ...input,
        email: 'pending-admin@example.test',
        registrationStatus: 'pending',
      });
      const anotherActive = store.createProfile({
        ...input,
        email: 'another-admin@example.test',
      });
      deleted.createdAt = '2030-01-04T00:00:00Z';
      next.createdAt = '2030-01-03T00:00:00Z';
      anotherActive.createdAt = '2030-01-02T00:00:00Z';
      // Postgres list() supplies newest-first order; preserve it while filtering.
      jest
        .spyOn(profiles, 'list')
        .mockResolvedValue([deleted, suspended, pending, next, anotherActive]);
      const member = store.listProfiles().find((p) => p.role === 'member')!;
      const rider = store.listProfiles().find((p) => p.role === 'rider')!;
      const order = store.createOrder(
        orderInput(member.id, {
          currentStatus:
            toStatus === 'rescheduled' ? 'failed_attempt' : 'out_for_delivery',
        }),
      );
      await service.update(order.id, rider, { toStatus });
      for (const admin of [deleted, suspended, pending, next, anotherActive]) {
        const alerts = store
          .listNotifications(admin.id)
          .filter((n) => n.data?.orderId === order.id);
        expect(alerts).toHaveLength(admin.id === next.id ? 1 : 0);
      }
    },
  );
});
