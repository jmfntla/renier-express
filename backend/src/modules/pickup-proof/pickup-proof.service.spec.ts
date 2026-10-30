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
  inMemoryProofOfPickupRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { StatusService } from '../status/status.service';
import { AiService } from '../ai/ai.service';
import { PickupProofService } from './pickup-proof.service';

describe('PickupProofService', () => {
  let store: AppStore;
  let service: PickupProofService;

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
        PickupProofService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(PickupProofService);
  });

  it('captures proof of pickup and advances the order to in transit', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;

    const order = store.createOrder({
      referenceCode: 'RE-20260508-POP-0001',
      senderId: member.id,
      recipientName: 'Mina',
      recipientContact: '09170000031',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-05-08',
      preferredDeliveryDate: '2026-05-09',
      itemDescription: 'Documents',
      assignedHub: 'makati',
      currentStatus: 'out_for_pickup',
      failedAttemptCount: 0,
    });

    const stop = store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: order.preferredPickupDate,
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: 'Sender',
      contactNumber: '09170000032',
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    });

    const result = await service.create(order.id, riderUser, {
      stopId: stop.id,
      photoPath: `pickup-photos/${order.id}/${stop.id}.jpg`,
      remarks: 'Collected from lobby',
    });

    expect(result.proof.riderId).toBe(riderProfile.id);
    expect(result.proof.photoPath).toContain('pickup-photos/');
    expect(result.order.currentStatus).toBe('in_transit');
    expect(store.getStop(stop.id)?.isCompleted).toBe(true);
    expect(store.getProofOfPickupForOrder(order.id)?.id).toBe(result.proof.id);
  });
});
