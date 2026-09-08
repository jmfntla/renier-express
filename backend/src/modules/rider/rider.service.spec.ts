import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRatingRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { SettingsService } from '../settings/settings.service';
import { RiderService } from './rider.service';

describe('RiderService', () => {
  let store: AppStore;
  let service: RiderService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryRatingRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        SettingsService,
        RiderService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(RiderService);
  });

  it('excludes draft rider batches from the rider delivery list', async () => {
    const profilesByEmail = new Map(
      store.listProfiles().map((profile) => [profile.email, profile] as const),
    );
    const riderUser = profilesByEmail.get('rider@renierexpress.local')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const confirmedOrder = store.createOrder({
      referenceCode: 'RE-20260510-3001',
      senderId: member.id,
      recipientName: 'Confirmed Rider Stop',
      recipientContact: '09170001001',
      pickupAddress: 'Pickup A',
      pickupLatitude: 14.55,
      pickupLongitude: 121.02,
      dropoffAddress: 'Dropoff A',
      dropoffLatitude: 14.61,
      dropoffLongitude: 121.07,
      preferredPickupDate: '2026-05-10',
      preferredDeliveryDate: '2026-05-10',
      itemDescription: 'Confirmed item',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      failedAttemptCount: 0,
    });
    const draftOrder = store.createOrder({
      referenceCode: 'RE-20260510-3002',
      senderId: member.id,
      recipientName: 'Draft Rider Stop',
      recipientContact: '09170001002',
      pickupAddress: 'Pickup B',
      pickupLatitude: 14.56,
      pickupLongitude: 121.03,
      dropoffAddress: 'Dropoff B',
      dropoffLatitude: 14.62,
      dropoffLongitude: 121.08,
      preferredPickupDate: '2026-05-10',
      preferredDeliveryDate: '2026-05-10',
      itemDescription: 'Draft item',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });

    const confirmedBatch = store.createBatch({
      batchDate: '2026-05-10',
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 1,
    });
    const draftBatch = store.createBatch({
      batchDate: '2026-05-10',
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 1,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 1,
    });

    store.createStop({
      orderId: confirmedOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-10',
      address: confirmedOrder.dropoffAddress,
      latitude: confirmedOrder.dropoffLatitude,
      longitude: confirmedOrder.dropoffLongitude,
      contactName: confirmedOrder.recipientName,
      contactNumber: confirmedOrder.recipientContact,
      batchId: confirmedBatch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });
    store.createStop({
      orderId: draftOrder.id,
      type: 'delivery',
      scheduledDate: '2026-05-10',
      address: draftOrder.dropoffAddress,
      latitude: draftOrder.dropoffLatitude,
      longitude: draftOrder.dropoffLongitude,
      contactName: draftOrder.recipientName,
      contactNumber: draftOrder.recipientContact,
      batchId: draftBatch.id,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
    });

    const deliveries = await service.getDeliveries(riderUser);
    const matchingOrderIds = deliveries.deliveries
      .filter(
        (delivery) =>
          delivery.orderId === confirmedOrder.id ||
          delivery.orderId === draftOrder.id,
      )
      .map((delivery) => delivery.orderId);

    expect(matchingOrderIds).toContain(confirmedOrder.id);
    expect(matchingOrderIds).not.toContain(draftOrder.id);
  });
});
