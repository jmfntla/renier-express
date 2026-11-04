jest.mock('child_process', () => ({
  execFile: jest.fn(),
}));

import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { execFile } from 'child_process';
import { runWithRequestContext } from '../../common/request-context';
import { AppStore } from '../../store/app.store';
import { OrderStatus } from '../../store/types';
import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import { OrderRepository } from '../../repositories/order.repository';
import { StopRepository } from '../../repositories/stop.repository';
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
} from '../../repositories/testing';
import { BatchService } from './batch.service';
import { RouteService } from '../route/route.service';

describe('BatchService', () => {
  let store: AppStore;
  let service: BatchService;
  let orderRepository: OrderRepository;
  let stopRepository: StopRepository;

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
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        logMailServiceProvider,
        SettingsService,
        RouteService,
        BatchService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(BatchService);
    orderRepository = moduleRef.get(OrderRepository);
    stopRepository = moduleRef.get(StopRepository);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('rejects manual assignment and confirmation for a suspended rider', async () => {
    const rider = store.listRiderProfiles()[0];
    store.getProfile(rider.profileId)!.isActive = false;
    const batch = store.createBatch({
      batchDate: '2026-10-03',
      assignedHub: 'makati',
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 0,
    });
    await expect(
      service.update(batch.id, { assignedRiderId: rider.id }),
    ).rejects.toThrow('Suspended riders cannot be assigned batches.');
    store.getBatch(batch.id)!.assignedRiderId = rider.id;
    await expect(
      service.update(batch.id, { isConfirmed: true }),
    ).rejects.toThrow('Suspended riders cannot be assigned batches.');
  });

  it('does not copy a suspended rider assignment when splitting or merging drafts', async () => {
    const rider = store.listRiderProfiles()[0];
    store.getProfile(rider.profileId)!.isActive = false;
    const input = {
      batchDate: '2026-10-03',
      assignedHub: 'makati' as const,
      assignedRiderId: rider.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 1,
    };
    const source = store.createBatch(input);
    const target = store.createBatch({ ...input, assignedRiderId: undefined });
    const stop = store.listStops()[0];
    await stopRepository.update(stop.id, { batchId: source.id });
    await expect(
      service.split(source.id, { stopIds: [stop.id] }),
    ).rejects.toThrow('Suspended riders cannot be assigned batches.');
    await expect(
      service.merge({ sourceBatchId: source.id, targetBatchId: target.id }),
    ).rejects.toThrow('Suspended riders cannot be assigned batches.');
    expect(store.getStop(stop.id)?.batchId).toBe(source.id);
    expect(store.getBatch(source.id)).toBeDefined();
    expect(store.getBatch(target.id)?.assignedRiderId).toBeUndefined();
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

  it('confirms carry-over delivery batches without skipping batched or assigned', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-1002',
      senderId: member.id,
      recipientName: 'Bea',
      recipientContact: '09170000015',
      pickupAddress: 'Hub',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'Delivery',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Carry-over box',
      assignedHub: 'makati',
      currentStatus: 'arrived_at_hub',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      clusterLabel: 2,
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

    const history = store.listOrderHistory(order.id);
    expect(store.getOrder(order.id)?.currentStatus).toBe('assigned');
    expect(history.slice(-2).map((entry) => entry.toStatus)).toEqual([
      'batched',
      'assigned',
    ]);
  });

  it('confirms regular draft batches by advancing confirmed orders to assigned', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-1003',
      senderId: member.id,
      recipientName: 'Cara',
      recipientContact: '09170000016',
      pickupAddress: 'Origin',
      pickupLatitude: 14.51,
      pickupLongitude: 121.01,
      dropoffAddress: 'Destination',
      dropoffLatitude: 14.62,
      dropoffLongitude: 121.12,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Regular booking',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-04-25',
      assignedHub: 'makati',
      clusterLabel: 3,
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

    const history = store.listOrderHistory(order.id);
    expect(store.getOrder(order.id)?.currentStatus).toBe('assigned');
    expect(history.slice(-2).map((entry) => entry.toStatus)).toEqual([
      'batched',
      'assigned',
    ]);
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

  describe('split with same-day pickup/delivery pairs', () => {
    const date = '2026-04-26';

    function seedOrder(referenceCode: string, deliveryDate = date) {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;
      return store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Dana',
        recipientContact: '09170000020',
        pickupAddress: 'P',
        pickupLatitude: 14.5,
        pickupLongitude: 121.0,
        dropoffAddress: 'Q',
        dropoffLatitude: 14.6,
        dropoffLongitude: 121.1,
        preferredPickupDate: date,
        preferredDeliveryDate: deliveryDate,
        itemDescription: 'Box',
        assignedHub: 'makati',
        currentStatus: 'batched',
        failedAttemptCount: 0,
      });
    }

    function seedStop(
      order: ReturnType<typeof seedOrder>,
      type: 'pickup' | 'delivery',
      batchId: string,
    ) {
      return store.createStop({
        orderId: order.id,
        type,
        scheduledDate: date,
        address: type === 'pickup' ? order.pickupAddress : order.dropoffAddress,
        latitude:
          type === 'pickup' ? order.pickupLatitude : order.dropoffLatitude,
        longitude:
          type === 'pickup' ? order.pickupLongitude : order.dropoffLongitude,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        batchId,
        assignedHub: order.assignedHub,
        isCompleted: false,
        isPriority: false,
      });
    }

    function seedBatch() {
      return store.createBatch({
        batchDate: date,
        assignedHub: 'makati',
        clusterLabel: 7,
        isManuallyCreated: false,
        isConfirmed: false,
        isRouteOptimized: false,
        stopCount: 0,
      });
    }

    it('rejects a split that separates a same-day pickup from its delivery', async () => {
      const batch = seedBatch();
      const sameDay = seedOrder('RE-20260426-0001');
      const other = seedOrder('RE-20260426-0002');
      const pickup = seedStop(sameDay, 'pickup', batch.id);
      const delivery = seedStop(sameDay, 'delivery', batch.id);
      seedStop(other, 'delivery', batch.id);

      await expect(
        service.split(batch.id, { stopIds: [delivery.id] }),
      ).rejects.toThrow(
        'Same-day pickup and delivery must stay in the same batch. Select both stops or neither for RE-20260426-0001.',
      );
      await expect(
        service.split(batch.id, { stopIds: [pickup.id] }),
      ).rejects.toThrow('RE-20260426-0001');

      // Nothing moved and no batch was created.
      expect(store.getStop(pickup.id)?.batchId).toBe(batch.id);
      expect(store.getStop(delivery.id)?.batchId).toBe(batch.id);
      expect(
        store.listBatches().filter((item) => item.batchDate === date),
      ).toHaveLength(1);
    });

    it('allows a split that moves both halves of a same-day pair together', async () => {
      const batch = seedBatch();
      const sameDay = seedOrder('RE-20260426-0003');
      const other = seedOrder('RE-20260426-0004');
      const pickup = seedStop(sameDay, 'pickup', batch.id);
      const delivery = seedStop(sameDay, 'delivery', batch.id);
      const remaining = seedStop(other, 'delivery', batch.id);

      const result = await service.split(batch.id, {
        stopIds: [pickup.id, delivery.id],
      });

      expect(result.newBatch.stops).toHaveLength(2);
      expect(store.getStop(pickup.id)?.batchId).toBe(result.newBatch.id);
      expect(store.getStop(delivery.id)?.batchId).toBe(result.newBatch.id);
      expect(store.getStop(remaining.id)?.batchId).toBe(batch.id);
    });

    it('still splits the pickup and delivery of a non-same-day order apart', async () => {
      const batch = seedBatch();
      const nextDay = seedOrder('RE-20260426-0005', '2026-04-27');
      const pickup = seedStop(nextDay, 'pickup', batch.id);
      const delivery = seedStop(nextDay, 'delivery', batch.id);

      const result = await service.split(batch.id, { stopIds: [pickup.id] });

      expect(store.getStop(pickup.id)?.batchId).toBe(result.newBatch.id);
      expect(store.getStop(delivery.id)?.batchId).toBe(batch.id);
    });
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

  it.each([false, true])(
    'does not auto-assign a suspended fleet (explicit selection: %s)',
    async (explicit) => {
      const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
      mockedExecFile.mockImplementation((...args: unknown[]) => {
        const callback = args[args.length - 1] as (
          error: Error | null,
          stdout: string,
          stderr: string,
        ) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as ReturnType<typeof execFile>;
      });

      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;

      const order = store.createOrder({
        referenceCode: 'RE-20260423-4501',
        senderId: member.id,
        recipientName: 'Carry Over',
        recipientContact: '09170000014',
        pickupAddress: 'Pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.01,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: 14.551,
        dropoffLongitude: 121.011,
        preferredPickupDate: '2026-04-24',
        preferredDeliveryDate: '2026-04-25',
        itemDescription: 'Carry-over delivery',
        assignedHub: 'makati',
        currentStatus: 'arrived_at_hub',
        failedAttemptCount: 0,
      });

      store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-04-25',
        address: order.dropoffAddress,
        latitude: order.dropoffLatitude,
        longitude: order.dropoffLongitude,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: order.assignedHub,
        isCompleted: false,
        isPriority: false,
      });

      const riders = store.listRiderProfiles();
      for (const rider of riders)
        store.getProfile(rider.profileId)!.isActive = false;
      const generated = await service.generate({
        date: '2026-04-25',
        ...(explicit
          ? { availableRiderIds: riders.map((rider) => rider.id) }
          : {}),
      });
      expect(generated.batches.length).toBeGreaterThan(0);
      expect(generated.batches.every((batch) => !batch.assignedRiderId)).toBe(
        true,
      );

      expect(store.getOrder(order.id)?.currentStatus).toBe('arrived_at_hub');
      expect(
        store.listOrderHistory(order.id).map((entry) => entry.toStatus),
      ).not.toContain('batched');

      const batch = store
        .listBatches()
        .find((item) => item.batchDate === '2026-04-25')!;
      await service.delete(batch.id);

      expect(store.getOrder(order.id)?.currentStatus).toBe('arrived_at_hub');
      expect(
        store.listOrderHistory(order.id).map((entry) => entry.toStatus),
      ).not.toContain('batched');
    },
  );

  it('keeps carry-over orders at arrived_at_hub while a batch is still in draft review', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260423-4501',
      senderId: member.id,
      recipientName: 'Carry Over',
      recipientContact: '09170000014',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.01,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.551,
      dropoffLongitude: 121.011,
      preferredPickupDate: '2026-04-24',
      preferredDeliveryDate: '2026-04-25',
      itemDescription: 'Carry-over delivery',
      assignedHub: 'makati',
      currentStatus: 'arrived_at_hub',
      failedAttemptCount: 0,
    });

    store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2026-04-25',
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    await service.generate({ date: '2026-04-25' });

    expect(store.getOrder(order.id)?.currentStatus).toBe('arrived_at_hub');
    expect(
      store.listOrderHistory(order.id).map((entry) => entry.toStatus),
    ).not.toContain('batched');

    const batch = store
      .listBatches()
      .find((item) => item.batchDate === '2026-04-25')!;
    await service.delete(batch.id);

    expect(store.getOrder(order.id)?.currentStatus).toBe('arrived_at_hub');
    expect(
      store.listOrderHistory(order.id).map((entry) => entry.toStatus),
    ).not.toContain('batched');
  });

  it('leaves the stops of a cancelled order out of generation', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    // Cancelling detaches a stop from its batch but leaves it on its original
    // date with no batch, which is exactly the shape generation used to treat
    // as "unbatched work for this date".
    const seed = (reference: string, currentStatus: OrderStatus) => {
      const order = store.createOrder({
        referenceCode: reference,
        senderId: member.id,
        recipientName: 'Cancelled Sweep',
        recipientContact: '09170000301',
        pickupAddress: 'Pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.01,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: 14.551,
        dropoffLongitude: 121.011,
        preferredPickupDate: '2026-06-18',
        preferredDeliveryDate: '2026-06-18',
        itemDescription: 'Sweep check',
        assignedHub: 'makati',
        currentStatus,
        failedAttemptCount: 0,
      });
      const stop = store.createStop({
        orderId: order.id,
        type: 'pickup',
        scheduledDate: '2026-06-18',
        address: order.pickupAddress,
        latitude: order.pickupLatitude,
        longitude: order.pickupLongitude,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: order.assignedHub,
        isCompleted: false,
        isPriority: false,
      });
      return { order, stop };
    };

    const cancelled = seed('RE-20260618-9001', 'cancelled');
    const live = seed('RE-20260618-9002', 'confirmed');

    const preview = await service.previewSummary('2026-06-18');
    expect(preview.stopCount).toBe(1);
    expect(preview.orderCount).toBe(1);

    const result = await service.generate({ date: '2026-06-18' });

    expect(store.getStop(cancelled.stop.id)?.batchId).toBeFalsy();
    expect(store.getStop(live.stop.id)?.batchId).toBeTruthy();

    const batchedOrderIds = new Set(
      store
        .listStops()
        .filter((stop) => stop.batchId)
        .map((stop) => stop.orderId),
    );
    expect(batchedOrderIds.has(cancelled.order.id)).toBe(false);

    // Nor may it resurface in the "assign these by hand" list the admin sees
    // next to the generated batches.
    expect(
      result.unassignedStops.some((stop) => stop.id === cancelled.stop.id),
    ).toBe(false);
  });

  describe('preview with abandoned drafts', () => {
    const date = '2026-06-19';

    beforeEach(() => {
      jest.mocked(execFile).mockImplementation((...args: unknown[]) => {
        const callback = args[args.length - 1] as (
          error: Error,
          stdout: string,
          stderr: string,
        ) => void;
        callback(new Error('Python unavailable'), '', '');
        return {} as ReturnType<typeof execFile>;
      });
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;
      for (const assignedHub of ['bulacan', 'makati'] as const) {
        const order = store.createOrder({
          referenceCode: `RE-20260619-${assignedHub}`,
          senderId: member.id,
          recipientName: 'Draft Preview',
          recipientContact: '09170000301',
          pickupAddress: 'Pickup',
          pickupLatitude: 14.55,
          pickupLongitude: 121.01,
          dropoffAddress: 'Dropoff',
          dropoffLatitude: 14.551,
          dropoffLongitude: 121.011,
          preferredPickupDate: date,
          preferredDeliveryDate: date,
          itemDescription: 'Draft preview check',
          assignedHub,
          currentStatus: 'confirmed',
          failedAttemptCount: 0,
        });
        for (const type of ['pickup', 'delivery'] as const) {
          store.createStop({
            orderId: order.id,
            type,
            scheduledDate: date,
            address:
              type === 'pickup' ? order.pickupAddress : order.dropoffAddress,
            latitude: order.pickupLatitude,
            longitude: order.pickupLongitude,
            contactName: order.recipientName,
            contactNumber: order.recipientContact,
            assignedHub,
            isCompleted: false,
            isPriority: false,
          });
        }
      }
    });

    it('preview counts stops held by unconfirmed drafts', async () => {
      const before = await service.previewSummary(date);
      expect(before.stopCount).toBe(4);
      const generated = await service.generate({ date });
      expect(generated.batches).toHaveLength(2);
      expect(generated.unassignedStops).toHaveLength(0);
      // GET /admin/batches?date= exposes the confirmation flag used on resume.
      expect(await service.list(date)).toEqual(
        expect.arrayContaining([
          expect.objectContaining({ isConfirmed: false }),
        ]),
      );

      expect(await service.previewSummary(date)).toEqual(before);
    });

    it('preview still excludes stops in confirmed batches', async () => {
      const before = await service.previewSummary(date);
      const generated = await service.generate({ date });
      const batch = generated.batches[0];
      const confirmedStops = store
        .listStops()
        .filter((stop) => stop.batchId === batch.id);
      const rider = store.listRiderProfiles()[0];
      await service.update(batch.id, {
        assignedRiderId: rider.id,
        isConfirmed: true,
      });

      // The other hub remains a draft: only the confirmed batch leaves preview.
      const preview = await service.previewSummary(date);
      expect(preview.stopCount).toBeGreaterThan(0);
      expect(preview.stopCount).toBe(before.stopCount - confirmedStops.length);
      expect(preview.pickupCount).toBe(1);
      expect(preview.deliveryCount).toBe(1);
      expect(preview.orderCount).toBe(1);
    });
  });

  it('never merges a batch past maxStopsPerBatch while absorbing undersized ones', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    // One tight geographic cluster of 30 stops. The clusterer splits it into
    // chunks of at most maxStopsPerBatch, so every plan starts legal and only
    // the undersized-batch absorption can push one over the cap.
    for (let index = 0; index < 30; index += 1) {
      const lat = 14.55 + index * 0.00005;
      const lng = 121.01 + index * 0.00005;
      const order = store.createOrder({
        referenceCode: `RE-20260620-C${String(index).padStart(2, '0')}`,
        senderId: member.id,
        recipientName: 'Cap Check',
        recipientContact: '09170000401',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-06-20',
        preferredDeliveryDate: '2026-06-20',
        itemDescription: 'Cap check',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });
      store.createStop({
        orderId: order.id,
        type: 'pickup',
        scheduledDate: '2026-06-20',
        address: order.pickupAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    }

    await service.generate({
      date: '2026-06-20',
      maxStopsPerBatch: 10,
      minStopsPerBatch: 12,
    });

    const generated = store
      .listBatches()
      .filter((batch) => batch.batchDate === '2026-06-20');
    expect(generated.length).toBeGreaterThan(0);

    for (const batch of generated) {
      const stopCount = store
        .listStops()
        .filter((stop) => stop.batchId === batch.id).length;
      expect(stopCount).toBeLessThanOrEqual(10);
    }
  });

  it('assigns generated north, central, and south clusters to their matching riders', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
      assignedHub: 'bulacan' | 'makati',
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Zone Test',
        recipientContact: '09170000100',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-18',
        preferredDeliveryDate: '2026-05-18',
        itemDescription: 'Cluster item',
        assignedHub,
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-18',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub,
        isCompleted: false,
        isPriority: false,
      });
    };

    const northStopA = createOrderAndStop(
      'RE-20260518-1001',
      14.72,
      120.98,
      'bulacan',
    );
    const northStopB = createOrderAndStop(
      'RE-20260518-1002',
      14.721,
      120.982,
      'bulacan',
    );
    const centralStopA = createOrderAndStop(
      'RE-20260518-1003',
      14.605,
      121.03,
      'makati',
    );
    const centralStopB = createOrderAndStop(
      'RE-20260518-1004',
      14.607,
      121.028,
      'makati',
    );
    const southStopA = createOrderAndStop(
      'RE-20260518-1005',
      14.535,
      121.04,
      'makati',
    );
    const southStopB = createOrderAndStop(
      'RE-20260518-1006',
      14.533,
      121.042,
      'makati',
    );

    await service.generate({
      date: '2026-05-18',
      availableRiderIds: [northRider.id, centralRider.id, southRider.id],
    });

    const northBatch = store.getBatch(store.getStop(northStopA.id)!.batchId!)!;
    const centralBatch = store.getBatch(
      store.getStop(centralStopA.id)!.batchId!,
    )!;
    const southBatch = store.getBatch(store.getStop(southStopA.id)!.batchId!)!;

    expect(store.getStop(northStopB.id)!.batchId).toBe(northBatch.id);
    expect(store.getStop(centralStopB.id)!.batchId).toBe(centralBatch.id);
    expect(store.getStop(southStopB.id)!.batchId).toBe(southBatch.id);
    expect(northBatch.assignedRiderId).toBe(northRider.id);
    expect(centralBatch.assignedRiderId).toBe(centralRider.id);
    expect(southBatch.assignedRiderId).toBe(southRider.id);
  });

  it('creates separate batches for isolated stops instead of collapsing all noise into one cross-city batch', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Noise Test',
        recipientContact: '09170000110',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-20',
        preferredDeliveryDate: '2026-05-20',
        itemDescription: 'Isolated stop',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-20',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    };

    const northStop = createOrderAndStop('RE-20260520-3001', 14.72, 121.03);
    const centralStop = createOrderAndStop('RE-20260520-3002', 14.603, 121.02);
    const southStop = createOrderAndStop('RE-20260520-3003', 14.406, 120.94);

    await service.generate({
      date: '2026-05-20',
      availableRiderIds: [northRider.id, centralRider.id, southRider.id],
    });

    const northBatch = store.getBatch(store.getStop(northStop.id)!.batchId!)!;
    const centralBatch = store.getBatch(
      store.getStop(centralStop.id)!.batchId!,
    )!;
    const southBatch = store.getBatch(store.getStop(southStop.id)!.batchId!)!;

    expect(new Set([northBatch.id, centralBatch.id, southBatch.id]).size).toBe(
      3,
    );
    expect(northBatch.stopCount).toBe(1);
    expect(centralBatch.stopCount).toBe(1);
    expect(southBatch.stopCount).toBe(1);
    expect(northBatch.assignedRiderId).toBe(northRider.id);
    expect(centralBatch.assignedRiderId).toBe(centralRider.id);
    expect(southBatch.assignedRiderId).toBe(southRider.id);
  });

  it('keeps same-day pickup and delivery in one generated batch even when clustering separates them', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    const order = store.createOrder({
      referenceCode: 'RE-20260510-4001',
      senderId: member.id,
      recipientName: 'Same Day Pair',
      recipientContact: '09170000113',
      pickupAddress: 'North Pickup',
      pickupLatitude: 14.705,
      pickupLongitude: 121.01,
      dropoffAddress: 'South Dropoff',
      dropoffLatitude: 14.49,
      dropoffLongitude: 121.025,
      preferredPickupDate: '2026-05-20',
      preferredDeliveryDate: '2026-05-20',
      itemDescription: 'Must stay together',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });

    const pickupStop = store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2026-05-20',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000114',
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const deliveryStop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2026-05-20',
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        const scriptPath = String((args[1] as string[])?.[0] ?? '');
        if (scriptPath.endsWith('cluster.py')) {
          callback(
            null,
            JSON.stringify({
              clusters: [
                { label: 0, cluster_id: 0, stop_ids: [pickupStop.id] },
                { label: 1, cluster_id: 1, stop_ids: [deliveryStop.id] },
              ],
              noise: [],
            }),
            '',
          );
        } else {
          callback(
            new Error(`Unexpected script ${String(args[0])} ${scriptPath}`),
            '',
            '',
          );
        }
        return {} as any;
      },
    );

    await service.generate({
      date: '2026-05-20',
      availableRiderIds: [northRider.id, southRider.id],
    });

    const pickupBatchId = store.getStop(pickupStop.id)?.batchId;
    const deliveryBatchId = store.getStop(deliveryStop.id)?.batchId;

    expect(pickupBatchId).toBeDefined();
    expect(deliveryBatchId).toBe(pickupBatchId);
    expect(
      store.listBatches().filter((batch) => batch.batchDate === '2026-05-20'),
    ).toHaveLength(1);
  });

  it('packs separate clusters into one rider batch when the same rider can absorb both clusters', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    store.getRiderProfile(centralRider.id)!.isAvailable = false;
    store.getRiderProfile(northRider.id)!.isAvailable = false;

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'South Cluster',
        recipientContact: '09170000111',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-11',
        preferredDeliveryDate: '2026-05-11',
        itemDescription: 'South work',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-11',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    };

    const makatiStopA = createOrderAndStop('RE-20260511-4001', 14.548, 121.041);
    const makatiStopB = createOrderAndStop('RE-20260511-4002', 14.549, 121.042);
    const imusStopA = createOrderAndStop('RE-20260511-4003', 14.406, 120.94);
    const imusStopB = createOrderAndStop('RE-20260511-4004', 14.407, 120.941);

    await service.generate({
      date: '2026-05-11',
      availableRiderIds: [southRider.id],
    });

    const makatiBatch = store.getBatch(
      store.getStop(makatiStopA.id)!.batchId!,
    )!;
    const imusBatch = store.getBatch(store.getStop(imusStopA.id)!.batchId!)!;

    expect(store.getStop(makatiStopB.id)!.batchId).toBe(makatiBatch.id);
    expect(store.getStop(imusStopB.id)!.batchId).toBe(imusBatch.id);
    expect(makatiBatch.id).toBe(imusBatch.id);
    expect(makatiBatch.assignedRiderId).toBe(southRider.id);
    expect(imusBatch.assignedRiderId).toBe(southRider.id);
    expect(makatiBatch.stopCount).toBe(4);
    expect(
      store.listBatches().filter((batch) => batch.batchDate === '2026-05-11'),
    ).toHaveLength(1);
  });

  it('splits one geographic cluster into separate batches when its stops were promised different time windows', async () => {
    // Objective 3's secondary qualifier, through the JS fallback path: the
    // fallback DBSCAN knows nothing about windows, so everything at one
    // address arrives as a single cluster and partitionClustersByTimeWindow
    // has to do the dividing. One rider is available, so without the window
    // rule the packer would put all five stops in one batch.
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    store.getRiderProfile(centralRider.id)!.isAvailable = false;
    store.getRiderProfile(northRider.id)!.isAvailable = false;

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
      timeWindowPreference?: 'morning' | 'afternoon' | 'evening',
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'One Address',
        recipientContact: '09170000113',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-13',
        preferredDeliveryDate: '2026-05-13',
        itemDescription: 'Bulk sender',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
        ...(timeWindowPreference ? { timeWindowPreference } : {}),
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-13',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        ...(timeWindowPreference ? { timeWindowPreference } : {}),
      });
    };

    const morning = [
      createOrderAndStop('RE-20260513-6001', 14.548, 121.041, 'morning'),
      createOrderAndStop('RE-20260513-6002', 14.5481, 121.0411, 'morning'),
      createOrderAndStop('RE-20260513-6003', 14.5482, 121.0412, 'morning'),
    ];
    const evening = [
      createOrderAndStop('RE-20260513-6004', 14.5483, 121.0413, 'evening'),
      createOrderAndStop('RE-20260513-6005', 14.5484, 121.0414, 'evening'),
    ];

    await service.generate({
      date: '2026-05-13',
      availableRiderIds: [southRider.id],
    });

    const batchIdOf = (stopId: string) => store.getStop(stopId)!.batchId!;
    const morningBatchIds = new Set(morning.map((stop) => batchIdOf(stop.id)));
    const eveningBatchIds = new Set(evening.map((stop) => batchIdOf(stop.id)));

    expect(morningBatchIds.size).toBe(1);
    expect(eveningBatchIds.size).toBe(1);
    expect([...morningBatchIds][0]).not.toBe([...eveningBatchIds][0]);

    const generatedBatches = store
      .listBatches()
      .filter((batch) => batch.batchDate === '2026-05-13');
    expect(generatedBatches).toHaveLength(2);
    // Proximity is unchanged: the same rider still runs both halves of the day.
    expect(
      generatedBatches.every(
        (batch) => batch.assignedRiderId === southRider.id,
      ),
    ).toBe(true);
    expect(
      generatedBatches
        .map((batch) => batch.stopCount)
        .sort((left, right) => left - right),
    ).toEqual([2, 3]);
  });

  it('leaves a batch under the minimum stop count rather than absorbing it into a different time window', async () => {
    // cluster.py now returns window-pure clusters, so this covers what happens
    // after them: minStopsPerBatch is an efficiency preference and the window
    // is a commitment, so the two-stop evening batch stays two stops instead of
    // being folded into the three-stop morning one.
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    store.getRiderProfile(centralRider.id)!.isAvailable = false;
    store.getRiderProfile(northRider.id)!.isAvailable = false;

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
      timeWindowPreference: 'morning' | 'afternoon' | 'evening',
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Windowed',
        recipientContact: '09170000114',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-14',
        preferredDeliveryDate: '2026-05-14',
        itemDescription: 'Windowed work',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
        timeWindowPreference,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-14',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        timeWindowPreference,
      });
    };

    const morning = [
      createOrderAndStop('RE-20260514-7001', 14.548, 121.041, 'morning'),
      createOrderAndStop('RE-20260514-7002', 14.5481, 121.0411, 'morning'),
      createOrderAndStop('RE-20260514-7003', 14.5482, 121.0412, 'morning'),
    ];
    const evening = [
      createOrderAndStop('RE-20260514-7004', 14.5483, 121.0413, 'evening'),
      createOrderAndStop('RE-20260514-7005', 14.5484, 121.0414, 'evening'),
    ];

    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        const scriptPath = String((args[1] as string[])?.[0] ?? '');
        if (scriptPath.endsWith('cluster.py')) {
          callback(
            null,
            JSON.stringify({
              clusters: [
                {
                  label: 0,
                  cluster_id: 0,
                  stop_ids: morning.map((stop) => stop.id),
                },
                {
                  label: 1,
                  cluster_id: 1,
                  stop_ids: evening.map((stop) => stop.id),
                },
              ],
              noise: [],
            }),
            '',
          );
        } else {
          callback(
            new Error(`Unexpected script ${String(args[0])} ${scriptPath}`),
            '',
            '',
          );
        }
        return {} as any;
      },
    );

    await service.generate({
      date: '2026-05-14',
      availableRiderIds: [southRider.id],
      minStopsPerBatch: 3,
    });

    const generatedBatches = store
      .listBatches()
      .filter((batch) => batch.batchDate === '2026-05-14');

    expect(generatedBatches).toHaveLength(2);
    expect(
      generatedBatches
        .map((batch) => batch.stopCount)
        .sort((left, right) => left - right),
    ).toEqual([2, 3]);

    const windowsOfBatch = (batchId: string) =>
      new Set(
        store
          .listStops()
          .filter((stop) => stop.batchId === batchId)
          .map((stop) => stop.timeWindowPreference),
      );
    for (const batch of generatedBatches) {
      expect(windowsOfBatch(batch.id).size).toBe(1);
    }
  });

  it('packs multiple assigned clusters into the minimum rider batch count allowed by max stops', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    store.getRiderProfile(centralRider.id)!.isAvailable = false;
    store.getRiderProfile(northRider.id)!.isAvailable = false;
    store.setSystemConfig('max_stops_per_batch', 5);

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Packed Cluster',
        recipientContact: '09170000112',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-12',
        preferredDeliveryDate: '2026-05-12',
        itemDescription: 'Packed work',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-12',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    };

    const clusterA = [
      createOrderAndStop('RE-20260512-5001', 14.548, 121.041),
      createOrderAndStop('RE-20260512-5002', 14.5485, 121.0415),
    ];
    const clusterB = [
      createOrderAndStop('RE-20260512-5003', 14.406, 120.94),
      createOrderAndStop('RE-20260512-5004', 14.4065, 120.9405),
    ];
    const clusterC = [
      createOrderAndStop('RE-20260512-5005', 14.53, 121.05),
      createOrderAndStop('RE-20260512-5006', 14.5305, 121.0505),
    ];

    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        const scriptPath = String((args[1] as string[])?.[0] ?? '');
        if (scriptPath.endsWith('cluster.py')) {
          callback(
            null,
            JSON.stringify({
              clusters: [
                {
                  label: 0,
                  cluster_id: 0,
                  stop_ids: clusterA.map((stop) => stop.id),
                },
                {
                  label: 1,
                  cluster_id: 1,
                  stop_ids: clusterB.map((stop) => stop.id),
                },
                {
                  label: 2,
                  cluster_id: 2,
                  stop_ids: clusterC.map((stop) => stop.id),
                },
              ],
              noise: [],
            }),
            '',
          );
        } else {
          callback(
            new Error(`Unexpected script ${String(args[0])} ${scriptPath}`),
            '',
            '',
          );
        }
        return {} as any;
      },
    );

    await service.generate({
      date: '2026-05-12',
      availableRiderIds: [southRider.id],
    });

    const generatedBatches = store
      .listBatches()
      .filter((batch) => batch.batchDate === '2026-05-12');

    expect(generatedBatches).toHaveLength(2);
    expect(generatedBatches.map((batch) => batch.assignedRiderId)).toEqual([
      southRider.id,
      southRider.id,
    ]);
    expect(
      generatedBatches
        .map((batch) => batch.stopCount)
        .sort((left, right) => left - right),
    ).toEqual([2, 4]);
  });

  it('uses every eligible rider once before reusing riders when clusters span the full coverage map', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    const createExtraRider = (
      email: string,
      fullName: string,
      coverageZone: string[],
    ) => {
      const profile = store.createProfile({
        fullName,
        role: 'rider',
        email,
        password: 'rider123',
        contactNumber: '09170000999',
        registrationStatus: 'approved',
        isActive: true,
      });
      const now = new Date().toISOString();
      const riderProfile = {
        id: `rider-${email}`,
        profileId: profile.id,
        coverageZone,
        isAvailable: true,
        vehiclePlate: 'TST-0001',
        createdAt: now,
        updatedAt: now,
      };
      (store as any).riderProfiles.push(riderProfile);
      return riderProfile;
    };

    const northLuzonRider = createExtraRider(
      'rider.north-luzon@renierexpress.local',
      'North Luzon Rider',
      ['Bulacan', 'Pampanga', 'Malolos'],
    );
    const makatiRider = createExtraRider(
      'rider.makati@renierexpress.local',
      'Makati BGC Rider',
      ['Makati', 'BGC', 'Taguig', 'Pasay'],
    );
    const caviteRider = createExtraRider(
      'rider.cavite@renierexpress.local',
      'Cavite Rider',
      ['Cavite', 'Imus', 'Bacoor', 'Dasmarinas', 'Makati'],
    );

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
      assignedHub: 'bulacan' | 'makati',
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Coverage Test',
        recipientContact: '09170000888',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-13',
        preferredDeliveryDate: '2026-05-13',
        itemDescription: 'Spread item',
        assignedHub,
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-13',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub,
        isCompleted: false,
        isPriority: false,
      });
    };

    const bulacanStop = createOrderAndStop(
      'RE-20260513-6001',
      14.847,
      120.811,
      'bulacan',
    );
    const northStop = createOrderAndStop(
      'RE-20260513-6002',
      14.704,
      121.012,
      'makati',
    );
    const centralStop = createOrderAndStop(
      'RE-20260513-6003',
      14.604,
      121.031,
      'makati',
    );
    const makatiStop = createOrderAndStop(
      'RE-20260513-6004',
      14.555,
      121.045,
      'makati',
    );
    const southStop = createOrderAndStop(
      'RE-20260513-6005',
      14.42,
      121.03,
      'makati',
    );
    const caviteStop = createOrderAndStop(
      'RE-20260513-6006',
      14.41,
      120.94,
      'makati',
    );

    let clusterCallCount = 0;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        const scriptPath = String((args[1] as string[])?.[0] ?? '');
        if (!scriptPath.endsWith('cluster.py')) {
          callback(
            new Error(`Unexpected script ${String(args[0])} ${scriptPath}`),
            '',
            '',
          );
          return {} as any;
        }

        clusterCallCount += 1;
        if (clusterCallCount === 1) {
          callback(
            null,
            JSON.stringify({
              clusters: [
                { label: 0, cluster_id: 0, stop_ids: [bulacanStop.id] },
              ],
              noise: [],
            }),
            '',
          );
          return {} as any;
        }

        callback(
          null,
          JSON.stringify({
            clusters: [
              { label: 0, cluster_id: 0, stop_ids: [northStop.id] },
              { label: 1, cluster_id: 1, stop_ids: [centralStop.id] },
              { label: 2, cluster_id: 2, stop_ids: [makatiStop.id] },
              { label: 3, cluster_id: 3, stop_ids: [southStop.id] },
              { label: 4, cluster_id: 4, stop_ids: [caviteStop.id] },
            ],
            noise: [],
          }),
          '',
        );
        return {} as any;
      },
    );

    await service.generate({
      date: '2026-05-13',
      availableRiderIds: [
        northLuzonRider.id,
        northRider.id,
        centralRider.id,
        makatiRider.id,
        southRider.id,
        caviteRider.id,
      ],
    });

    const generatedBatches = store
      .listBatches()
      .filter((batch) => batch.batchDate === '2026-05-13');

    expect(generatedBatches).toHaveLength(6);
    expect(
      new Set(generatedBatches.map((batch) => batch.assignedRiderId)).size,
    ).toBe(6);
  });

  it('can borrow riders outside the hub-matched coverage set when one hub needs the full fleet', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const northRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.north@renierexpress.local')!.id,
    )!;
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    const createExtraRider = (
      email: string,
      fullName: string,
      coverageZone: string[],
    ) => {
      const profile = store.createProfile({
        fullName,
        role: 'rider',
        email,
        password: 'rider123',
        contactNumber: '09170000777',
        registrationStatus: 'approved',
        isActive: true,
      });
      const now = new Date().toISOString();
      const riderProfile = {
        id: `rider-${email}`,
        profileId: profile.id,
        coverageZone,
        isAvailable: true,
        vehiclePlate: 'TST-0002',
        createdAt: now,
        updatedAt: now,
      };
      (store as any).riderProfiles.push(riderProfile);
      return riderProfile;
    };

    const northLuzonRider = createExtraRider(
      'rider.north-luzon@renierexpress.local',
      'North Luzon Rider',
      ['Bulacan', 'Pampanga', 'Malolos'],
    );
    const makatiRider = createExtraRider(
      'rider.makati@renierexpress.local',
      'Makati BGC Rider',
      ['Makati', 'BGC', 'Taguig'],
    );
    const caviteRider = createExtraRider(
      'rider.cavite@renierexpress.local',
      'Cavite Rider',
      ['Cavite', 'Imus', 'Bacoor', 'Dasmarinas'],
    );

    const createOrderAndStop = (
      referenceCode: string,
      lat: number,
      lng: number,
    ) => {
      const order = store.createOrder({
        referenceCode,
        senderId: member.id,
        recipientName: 'Borrowed Fleet',
        recipientContact: '09170000666',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-14',
        preferredDeliveryDate: '2026-05-14',
        itemDescription: 'Bulacan overflow',
        assignedHub: 'bulacan',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
      });

      return store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-14',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        assignedHub: 'bulacan',
        isCompleted: false,
        isPriority: false,
      });
    };

    const bulacanStops = [
      createOrderAndStop('RE-20260514-7001', 14.847, 120.811),
      createOrderAndStop('RE-20260514-7002', 14.842, 120.887),
      createOrderAndStop('RE-20260514-7003', 14.817, 121.001),
      createOrderAndStop('RE-20260514-7004', 14.915, 120.765),
      createOrderAndStop('RE-20260514-7005', 14.903, 120.85),
      createOrderAndStop('RE-20260514-7006', 14.955, 120.898),
    ];

    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        const scriptPath = String((args[1] as string[])?.[0] ?? '');
        if (!scriptPath.endsWith('cluster.py')) {
          callback(
            new Error(`Unexpected script ${String(args[0])} ${scriptPath}`),
            '',
            '',
          );
          return {} as any;
        }

        callback(
          null,
          JSON.stringify({
            clusters: bulacanStops.map((stop, index) => ({
              label: index,
              cluster_id: index,
              stop_ids: [stop.id],
            })),
            noise: [],
          }),
          '',
        );
        return {} as any;
      },
    );

    await service.generate({
      date: '2026-05-14',
      availableRiderIds: [
        northLuzonRider.id,
        northRider.id,
        centralRider.id,
        makatiRider.id,
        southRider.id,
        caviteRider.id,
      ],
    });

    const generatedBatches = store
      .listBatches()
      .filter((batch) => batch.batchDate === '2026-05-14');

    expect(generatedBatches).toHaveLength(6);
    expect(
      new Set(generatedBatches.map((batch) => batch.assignedRiderId)).size,
    ).toBe(6);
  });

  it('spills a new south-adjacent cluster to a lower-load nearby rider when the exact rider is overloaded', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation(
      (...args: any[]) => {
        const callback = args[args.length - 1] as (...a: any[]) => void;
        callback(
          new Error('ModuleNotFoundError: No module named sklearn'),
          '',
          '',
        );
        return {} as any;
      },
    );

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const centralRider = store.getRiderByProfileId(
      profilesByEmail.get('rider@renierexpress.local')!.id,
    )!;
    const southRider = store.getRiderByProfileId(
      profilesByEmail.get('rider.south@renierexpress.local')!.id,
    )!;

    const heavyBatch = store.createBatch({
      batchDate: '2026-05-09',
      assignedHub: 'makati',
      assignedRiderId: southRider.id,
      clusterLabel: 91,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 18,
    });

    for (let index = 0; index < 18; index += 1) {
      const lat = 14.53 + index * 0.0002;
      const lng = 121.04 + index * 0.0002;
      const order = store.createOrder({
        referenceCode: `RE-20260509-H${String(index).padStart(2, '0')}`,
        senderId: member.id,
        recipientName: 'Heavy South',
        recipientContact: '09170000101',
        pickupAddress: 'Pickup',
        pickupLatitude: lat,
        pickupLongitude: lng,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: lat,
        dropoffLongitude: lng,
        preferredPickupDate: '2026-05-09',
        preferredDeliveryDate: '2026-05-09',
        itemDescription: 'Heavy load',
        assignedHub: 'makati',
        currentStatus: 'assigned',
        failedAttemptCount: 0,
      });

      store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-05-09',
        address: order.dropoffAddress,
        latitude: lat,
        longitude: lng,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        batchId: heavyBatch.id,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
      });
    }

    const lightOrderA = store.createOrder({
      referenceCode: 'RE-20260509-2001',
      senderId: member.id,
      recipientName: 'Nearby Relief',
      recipientContact: '09170000102',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.548,
      pickupLongitude: 121.041,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.548,
      dropoffLongitude: 121.041,
      preferredPickupDate: '2026-05-09',
      preferredDeliveryDate: '2026-05-09',
      itemDescription: 'Needs relief rider',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });
    const lightStopA = store.createStop({
      orderId: lightOrderA.id,
      type: 'delivery',
      scheduledDate: '2026-05-09',
      address: lightOrderA.dropoffAddress,
      latitude: lightOrderA.dropoffLatitude,
      longitude: lightOrderA.dropoffLongitude,
      contactName: lightOrderA.recipientName,
      contactNumber: lightOrderA.recipientContact,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const lightOrderB = store.createOrder({
      referenceCode: 'RE-20260509-2002',
      senderId: member.id,
      recipientName: 'Nearby Relief 2',
      recipientContact: '09170000103',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.549,
      pickupLongitude: 121.043,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.549,
      dropoffLongitude: 121.043,
      preferredPickupDate: '2026-05-09',
      preferredDeliveryDate: '2026-05-09',
      itemDescription: 'Needs relief rider',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });
    const lightStopB = store.createStop({
      orderId: lightOrderB.id,
      type: 'delivery',
      scheduledDate: '2026-05-09',
      address: lightOrderB.dropoffAddress,
      latitude: lightOrderB.dropoffLatitude,
      longitude: lightOrderB.dropoffLongitude,
      contactName: lightOrderB.recipientName,
      contactNumber: lightOrderB.recipientContact,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    await service.generate({
      date: '2026-05-09',
      availableRiderIds: [centralRider.id, southRider.id],
    });

    const reliefBatch = store.getBatch(store.getStop(lightStopA.id)!.batchId!)!;
    expect(store.getStop(lightStopB.id)!.batchId).toBe(reliefBatch.id);
    expect(reliefBatch.assignedRiderId).toBe(centralRider.id);
  });
  describe('test-run scoping', () => {
    const seedOrderStopAndBatch = (options: {
      referenceCode: string;
      date: string;
      testRunId?: string;
      batched: boolean;
    }) => {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;

      const order = store.createOrder({
        referenceCode: options.referenceCode,
        senderId: member.id,
        recipientName: 'Scope Test',
        recipientContact: '09170000200',
        pickupAddress: 'Pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.02,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: 14.56,
        dropoffLongitude: 121.03,
        preferredPickupDate: options.date,
        preferredDeliveryDate: options.date,
        itemDescription: 'Scoped item',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
        testRunId: options.testRunId,
      });

      const batch = options.batched
        ? store.createBatch({
            batchDate: options.date,
            assignedHub: 'makati',
            clusterLabel: 1,
            isManuallyCreated: false,
            isConfirmed: false,
            isRouteOptimized: false,
            stopCount: 1,
            testRunId: options.testRunId,
          })
        : undefined;

      const stop = store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: options.date,
        address: order.dropoffAddress,
        latitude: order.dropoffLatitude,
        longitude: order.dropoffLongitude,
        contactName: order.recipientName,
        contactNumber: order.recipientContact,
        batchId: batch?.id,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        testRunId: options.testRunId,
      });

      return { order, stop, batch };
    };

    it('hides simulation batches from an ordinary request and vice versa', async () => {
      const real = seedOrderStopAndBatch({
        referenceCode: 'RE-20260601-3001',
        date: '2026-06-01',
        batched: true,
      });
      const simulated = seedOrderStopAndBatch({
        referenceCode: 'RE-20260601-3002',
        date: '2026-06-01',
        testRunId: 'sim-1',
        batched: true,
      });

      const plain = await service.list('2026-06-01');
      expect(plain.map((item) => item.id)).toEqual([real.batch!.id]);
      expect(plain[0].orderCount).toBe(1);

      const scoped = await runWithRequestContext({ testRunId: 'sim-1' }, () =>
        service.list('2026-06-01'),
      );
      expect(scoped.map((item) => item.id)).toEqual([simulated.batch!.id]);
      expect(scoped[0].orderCount).toBe(1);
    });

    it("keeps simulation stops out of an untagged batch's eligible stops", async () => {
      const real = seedOrderStopAndBatch({
        referenceCode: 'RE-20260602-3003',
        date: '2026-06-02',
        batched: true,
      });
      const loose = seedOrderStopAndBatch({
        referenceCode: 'RE-20260602-3004',
        date: '2026-06-02',
        batched: false,
      });
      const looseSimulated = seedOrderStopAndBatch({
        referenceCode: 'RE-20260602-3005',
        date: '2026-06-02',
        testRunId: 'sim-1',
        batched: false,
      });

      const eligible = await service.eligibleStops(real.batch!.id);
      expect(eligible.map((stop) => stop.id)).toEqual([loose.stop.id]);

      const scoped = await runWithRequestContext({ testRunId: 'sim-1' }, () =>
        service.eligibleStops(real.batch!.id),
      );
      expect(scoped.map((stop) => stop.id)).toEqual([looseSimulated.stop.id]);
    });

    it('counts only untagged stops in the preview summary', async () => {
      seedOrderStopAndBatch({
        referenceCode: 'RE-20260603-3006',
        date: '2026-06-03',
        batched: false,
      });
      seedOrderStopAndBatch({
        referenceCode: 'RE-20260603-3007',
        date: '2026-06-03',
        testRunId: 'sim-1',
        batched: false,
      });

      await expect(service.previewSummary('2026-06-03')).resolves.toMatchObject(
        {
          stopCount: 1,
          orderCount: 1,
        },
      );
    });
  });

  describe('batch status', () => {
    const seedBatch = (currentStatus: OrderStatus, isConfirmed: boolean) => {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;

      const order = store.createOrder({
        referenceCode: 'RE-20260604-4001',
        senderId: member.id,
        recipientName: 'Status Test',
        recipientContact: '09170000201',
        pickupAddress: 'Pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.02,
        dropoffAddress: 'Dropoff',
        dropoffLatitude: 14.56,
        dropoffLongitude: 121.03,
        preferredPickupDate: '2026-06-04',
        preferredDeliveryDate: '2026-06-04',
        itemDescription: 'Status item',
        assignedHub: 'makati',
        currentStatus,
        failedAttemptCount: 0,
      });

      const batch = store.createBatch({
        batchDate: '2026-06-04',
        assignedHub: 'makati',
        clusterLabel: 1,
        isManuallyCreated: false,
        isConfirmed,
        isRouteOptimized: false,
        stopCount: 1,
      });

      store.createStop({
        orderId: order.id,
        type: 'delivery',
        scheduledDate: '2026-06-04',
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

      return batch;
    };

    it('gives the list and the detail the same status for one batch', async () => {
      const batch = seedBatch('in_transit', true);

      const [listItem] = await service.list('2026-06-04');
      const detail = await service.get(batch.id);

      expect(listItem.status).toBe('active');
      expect(listItem.statusLabel).toBe('In Progress');
      expect(detail.status).toBe(listItem.status);
      expect(detail.statusLabel).toBe(listItem.statusLabel);
    });

    it('labels an unconfirmed batch Unassigned on both endpoints', async () => {
      const batch = seedBatch('confirmed', false);

      const [listItem] = await service.list('2026-06-04');
      const detail = await service.get(batch.id);

      expect(listItem.status).toBe('draft');
      expect(listItem.statusLabel).toBe('Draft');
      expect(detail.status).toBe('draft');
      expect(detail.statusLabel).toBe('Draft');
    });
  });
  describe('unconfirm', () => {
    /**
     * A confirmed batch with one rider, one order and one delivery stop —
     * the state `update({ isConfirmed: true })` leaves behind.
     */
    const seedConfirmedBatch = async (reference: string) => {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;
      const riderUser = store
        .listProfiles()
        .find((profile) => profile.role === 'rider')!;
      const riderProfile = store.getRiderByProfileId(riderUser.id)!;

      const order = store.createOrder({
        referenceCode: reference,
        senderId: member.id,
        recipientName: 'Cara',
        recipientContact: '09170000021',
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
        clusterLabel: 7,
        isManuallyCreated: false,
        isConfirmed: false,
        isRouteOptimized: false,
        stopCount: 1,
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
        batchId: batch.id,
        assignedHub: order.assignedHub,
        isCompleted: false,
        isPriority: false,
      });

      // Go through the real confirm path so the test starts from the state an
      // admin actually produces, not a hand-built approximation of it.
      await service.update(batch.id, {
        assignedRiderId: riderProfile.id,
        isConfirmed: true,
      });

      return { batch, order, stop, riderUser, riderProfile };
    };

    it('releases an untouched confirmed batch back to editable', async () => {
      const { batch, order } = await seedConfirmedBatch('RE-20260423-2001');
      expect(store.getOrder(order.id)?.currentStatus).toBe('assigned');

      const result = await service.unconfirm(batch.id);

      expect(result.isConfirmed).toBe(false);
      expect(store.getOrder(order.id)?.currentStatus).toBe('batched');
      // The point of unconfirming: the edit paths open up again.
      await expect(service.delete(batch.id)).resolves.toMatchObject({
        deletedBatchId: batch.id,
      });
    });

    it('keeps the rider assigned and tells them the work is on hold', async () => {
      const { batch, riderUser, riderProfile } =
        await seedConfirmedBatch('RE-20260423-2002');

      const result = await service.unconfirm(batch.id);

      expect(result.assignedRiderId).toBe(riderProfile.id);
      const alert = store
        .listNotifications(riderUser.id)
        .find((item) => item.title === 'Batch on hold');
      expect(alert).toBeDefined();
      expect(alert?.isPersistentAlert).toBe(true);
      expect(alert?.data).toMatchObject({ batchId: batch.id });
    });

    it('leaves the batch alone once a stop has been completed', async () => {
      const { batch, order, stop } =
        await seedConfirmedBatch('RE-20260423-2003');
      await stopRepository.update(stop.id, { isCompleted: true });

      await expect(service.unconfirm(batch.id)).rejects.toThrow(
        /already underway/i,
      );
      expect(store.getBatch(batch.id)?.isConfirmed).toBe(true);
      expect(store.getOrder(order.id)?.currentStatus).toBe('assigned');
    });

    it.each<OrderStatus>(['out_for_pickup', 'out_for_delivery'])(
      'leaves the batch alone once an order has moved to %s',
      async (status) => {
        const { batch, order } = await seedConfirmedBatch(
          `RE-20260423-21${status.length}`,
        );
        await orderRepository.update(order.id, { currentStatus: status });

        await expect(service.unconfirm(batch.id)).rejects.toThrow(
          /already underway/i,
        );
        expect(store.getBatch(batch.id)?.isConfirmed).toBe(true);
      },
    );

    it('does not let a cancelled order block the rest of the batch', async () => {
      const { batch, order } = await seedConfirmedBatch('RE-20260423-2004');
      await orderRepository.update(order.id, { currentStatus: 'cancelled' });

      const result = await service.unconfirm(batch.id);

      expect(result.isConfirmed).toBe(false);
      // Not ours to rewind — confirming never moved it to `assigned`.
      expect(store.getOrder(order.id)?.currentStatus).toBe('cancelled');
    });

    it('only writes history the transition table allows', async () => {
      const { batch, order } = await seedConfirmedBatch('RE-20260423-2005');

      await service.unconfirm(batch.id);

      const history = store.listOrderHistory(order.id);
      expect(history.at(-1)).toMatchObject({
        fromStatus: 'assigned',
        toStatus: 'batched',
      });
      // `fromStatus` is absent only on the row that records the order being
      // created, which is not a transition and has no edge to check.
      for (const entry of history) {
        if (entry.fromStatus === undefined) {
          continue;
        }
        expect(STATUS_TRANSITIONS[entry.fromStatus]).toContain(entry.toStatus);
      }
    });

    it('refuses a batch that was never confirmed', async () => {
      const batch = store.createBatch({
        batchDate: '2026-04-25',
        assignedHub: 'makati',
        clusterLabel: 8,
        isManuallyCreated: false,
        isConfirmed: false,
        isRouteOptimized: false,
        stopCount: 0,
      });

      await expect(service.unconfirm(batch.id)).rejects.toThrow(
        /nothing to undo/i,
      );
    });

    it('refuses to unconfirm through the update field', async () => {
      const { batch, order } = await seedConfirmedBatch('RE-20260423-2006');

      await expect(
        service.update(batch.id, { isConfirmed: false }),
      ).rejects.toThrow(/undo the confirmation/i);
      // The flag must not flip without the orders walking back with it.
      expect(store.getBatch(batch.id)?.isConfirmed).toBe(true);
      expect(store.getOrder(order.id)?.currentStatus).toBe('assigned');
    });
  });
});
