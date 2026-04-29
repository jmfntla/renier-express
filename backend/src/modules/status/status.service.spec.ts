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
});
