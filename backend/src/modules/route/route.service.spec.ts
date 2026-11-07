jest.mock('child_process', () => ({
  execFile: jest.fn(),
}));

import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { execFile } from 'child_process';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  logMailServiceProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { RouteService } from './route.service';

describe('RouteService', () => {
  let store: AppStore;
  let service: RouteService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        logMailServiceProvider,
        RouteService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(RouteService);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('falls back to JS route ordering when Python optimization is unavailable', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    (mockedExecFile as jest.MockedFunction<any>).mockImplementation((...args: any[]) => {
      const callback = args[args.length - 1] as (...a: any[]) => void;
      callback(new Error('ModuleNotFoundError: No module named ortools'), '', '');
      return {} as any;
    });

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const firstOrder = store.createOrder({
      referenceCode: 'RE-20260503-1001',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'A',
      pickupLatitude: 14.55,
      pickupLongitude: 121.02,
      dropoffAddress: 'B',
      dropoffLatitude: 14.556,
      dropoffLongitude: 121.028,
      preferredPickupDate: '2026-05-03',
      preferredDeliveryDate: '2026-05-03',
      itemDescription: 'Documents',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });

    const secondOrder = store.createOrder({
      referenceCode: 'RE-20260503-1002',
      senderId: member.id,
      recipientName: 'Ben',
      recipientContact: '09170000010',
      pickupAddress: 'C',
      pickupLatitude: 14.6,
      pickupLongitude: 121.05,
      dropoffAddress: 'D',
      dropoffLatitude: 14.68,
      dropoffLongitude: 121.09,
      preferredPickupDate: '2026-05-03',
      preferredDeliveryDate: '2026-05-03',
      itemDescription: 'Parcel',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-05-03',
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 1,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 2,
    });

    const nearStop = store.createStop({
      orderId: firstOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-03',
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

    const farStop = store.createStop({
      orderId: secondOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-03',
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

    const notify = jest.spyOn(NotificationService.prototype, 'notify');
    const result = await service.optimize(batch.id);
    const riderCall = notify.mock.calls.find(call => call[1] === 'Route optimized');
    expect(riderCall?.[2]).toBe('Your route for batch RE-20260503-MKT-02 for 2026-05-03 is ready.');
    expect(riderCall?.[2]).not.toContain(batch.id);
    expect(riderCall?.[3]).toEqual({ batchId: batch.id, orderedStopIds: result.orderedStopIds });

    expect(result.batchId).toBe(batch.id);
    expect(result.orderedStopIds).toEqual([nearStop.id, farStop.id]);
    expect(result.totalDistanceKm).toBeGreaterThan(0);
    expect(result.estimatedDurationHours).toBeGreaterThan(0);
    expect(store.getBatch(batch.id)?.isRouteOptimized).toBe(true);
    expect(store.getStop(nearStop.id)?.routeSequenceIndex).toBe(0);
    expect(store.getStop(farStop.id)?.routeSequenceIndex).toBe(1);

    // A missing batch after planning must not expose the UUID in text.
    const planSpy = jest.spyOn(service as any, 'buildRoutePlan').mockResolvedValue({
      batchDate: batch.batchDate,
      assignedRiderId: riderProfile.id,
      orderedStopIds: result.orderedStopIds,
      totalDistanceKm: result.totalDistanceKm,
      estimatedDurationHours: result.estimatedDurationHours,
      orderIds: [firstOrder.id, secondOrder.id],
    });
    const batchSpy = jest.spyOn(service['batches'], 'getById')
      .mockResolvedValue(undefined);
    try {
      notify.mockClear();
      await service.optimize(batch.id);
      const fallbackCall = notify.mock.calls.find(call => call[1] === 'Route optimized');
      expect(fallbackCall?.[2]).toBe('Your route for 2026-05-03 is ready.');
      expect(fallbackCall?.[2]).not.toContain(batch.id);
    } finally {
      batchSpy.mockRestore();
      planSpy.mockRestore();
    }
  });

  it('keeps pickup before delivery when optimization output reverses a same-day pair', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;

    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = store.createOrder({
      referenceCode: 'RE-20260503-2001',
      senderId: member.id,
      recipientName: 'Cara',
      recipientContact: '09170000011',
      pickupAddress: 'Pickup Point',
      pickupLatitude: 14.552,
      pickupLongitude: 121.018,
      dropoffAddress: 'Dropoff Point',
      dropoffLatitude: 14.612,
      dropoffLongitude: 121.072,
      preferredPickupDate: '2026-05-03',
      preferredDeliveryDate: '2026-05-03',
      itemDescription: 'Envelope',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-05-03',
      assignedHub: 'makati',
      clusterLabel: 2,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 2,
    });

    const pickupStop = store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: '2026-05-03',
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000012',
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const deliveryStop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2026-05-03',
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

    (mockedExecFile as jest.MockedFunction<any>).mockImplementation((...args: any[]) => {
      const callback = args[args.length - 1] as (...a: any[]) => void;
      callback(null, JSON.stringify({
        ordered_stop_ids: [deliveryStop.id, pickupStop.id],
        total_distance_km: 7.4,
        estimated_duration_hours: 0.8,
      }), '');
      return {} as any;
    });

    const result = await service.optimize(batch.id);

    expect(result.orderedStopIds).toEqual([pickupStop.id, deliveryStop.id]);
    expect(store.getStop(pickupStop.id)?.routeSequenceIndex).toBe(0);
    expect(store.getStop(deliveryStop.id)?.routeSequenceIndex).toBe(1);
  });

  it('allows other stops between same-day pickup and delivery as long as pickup stays first', async () => {
    const mockedExecFile = execFile as jest.MockedFunction<typeof execFile>;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const sameDayOrder = store.createOrder({
      referenceCode: 'RE-20260503-3001',
      senderId: member.id,
      recipientName: 'Dana',
      recipientContact: '09170000013',
      pickupAddress: 'Pickup Point',
      pickupLatitude: 14.552,
      pickupLongitude: 121.018,
      dropoffAddress: 'Dropoff Point',
      dropoffLatitude: 14.612,
      dropoffLongitude: 121.072,
      preferredPickupDate: '2026-05-03',
      preferredDeliveryDate: '2026-05-03',
      itemDescription: 'Small parcel',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });

    const otherOrder = store.createOrder({
      referenceCode: 'RE-20260503-3002',
      senderId: member.id,
      recipientName: 'Eli',
      recipientContact: '09170000014',
      pickupAddress: 'Other Pickup',
      pickupLatitude: 14.57,
      pickupLongitude: 121.03,
      dropoffAddress: 'Other Dropoff',
      dropoffLatitude: 14.58,
      dropoffLongitude: 121.04,
      preferredPickupDate: '2026-05-02',
      preferredDeliveryDate: '2026-05-03',
      itemDescription: 'Other parcel',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });

    const batch = store.createBatch({
      batchDate: '2026-05-03',
      assignedHub: 'makati',
      clusterLabel: 3,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 3,
    });

    const pickupStop = store.createStop({
      orderId: sameDayOrder.id,
      type: 'pickup',
      scheduledDate: '2026-05-03',
      address: sameDayOrder.pickupAddress,
      latitude: sameDayOrder.pickupLatitude,
      longitude: sameDayOrder.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000015',
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const otherStop = store.createStop({
      orderId: otherOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-03',
      address: otherOrder.dropoffAddress,
      latitude: otherOrder.dropoffLatitude,
      longitude: otherOrder.dropoffLongitude,
      contactName: otherOrder.recipientName,
      contactNumber: otherOrder.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const deliveryStop = store.createStop({
      orderId: sameDayOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-03',
      address: sameDayOrder.dropoffAddress,
      latitude: sameDayOrder.dropoffLatitude,
      longitude: sameDayOrder.dropoffLongitude,
      contactName: sameDayOrder.recipientName,
      contactNumber: sameDayOrder.recipientContact,
      batchId: batch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    (mockedExecFile as jest.MockedFunction<any>).mockImplementation((...args: any[]) => {
      const callback = args[args.length - 1] as (...a: any[]) => void;
      callback(null, JSON.stringify({
        ordered_stop_ids: [pickupStop.id, otherStop.id, deliveryStop.id],
        total_distance_km: 9.1,
        estimated_duration_hours: 1.0,
      }), '');
      return {} as any;
    });

    const result = await service.optimize(batch.id);

    expect(result.orderedStopIds).toEqual([
      pickupStop.id,
      otherStop.id,
      deliveryStop.id,
    ]);
    expect(store.getStop(pickupStop.id)?.routeSequenceIndex).toBe(0);
    expect(store.getStop(otherStop.id)?.routeSequenceIndex).toBe(1);
    expect(store.getStop(deliveryStop.id)?.routeSequenceIndex).toBe(2);
  });
});
