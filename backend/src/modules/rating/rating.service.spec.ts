import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { BadRequestException } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import {
  inMemoryOrderRepositoryProvider,
  inMemoryProofOfDeliveryRepositoryProvider,
  inMemoryRatingRepositoryProvider,
} from '../../repositories/testing';
import { Profile } from '../../store/types';
import { RatingService } from './rating.service';

describe('RatingService', () => {
  let store: AppStore;
  let service: RatingService;
  let member: Profile;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryOrderRepositoryProvider,
        inMemoryProofOfDeliveryRepositoryProvider,
        inMemoryRatingRepositoryProvider,
        RatingService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(RatingService);
    member = store.listProfiles().find((p) => p.role === 'member')!;
  });

  function seedDeliveredOrder(): { orderId: string; riderId: string } {
    const rider = store.listRiderProfiles()[0];
    const order = store.createOrder({
      referenceCode: 'RE-RATING-0001',
      senderId: member.id,
      recipientName: 'Recipient',
      recipientContact: '09170000099',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-06-19',
      preferredDeliveryDate: '2026-06-19',
      itemDescription: 'Item',
      assignedHub: 'makati',
      currentStatus: 'delivered',
      failedAttemptCount: 0,
    });
    const stop = store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: '2026-06-19',
      address: 'Dropoff',
      latitude: 14.6,
      longitude: 121.1,
      contactName: 'Recipient',
      contactNumber: '09170000099',
      assignedHub: 'makati',
      isCompleted: true,
      isPriority: false,
    });
    store.createProofOfDelivery({
      orderId: order.id,
      stopId: stop.id,
      riderId: rider.id,
      photoPath: 'pod/photo.jpg',
      signaturePath: 'pod/sig.png',
      paymentStatus: 'paid',
      capturedAt: new Date().toISOString(),
    });
    return { orderId: order.id, riderId: rider.id };
  }

  it('rates a delivered order and updates the rider summary', async () => {
    const { orderId, riderId } = seedDeliveredOrder();

    const rating = await service.rateBooking(member, orderId, {
      stars: 4,
      comment: 'Great service',
    });
    expect(rating.stars).toBe(4);
    expect(rating.riderId).toBe(riderId);

    const summary = await service.getRiderSummary(riderId);
    expect(summary.count).toBe(1);
    expect(summary.average).toBe(4);
  });

  it('rejects a second rating for the same order', async () => {
    const { orderId } = seedDeliveredOrder();
    await service.rateBooking(member, orderId, { stars: 5 });
    await expect(
      service.rateBooking(member, orderId, { stars: 3 }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('rejects rating an order that is not delivered', async () => {
    const order = store.createOrder({
      referenceCode: 'RE-RATING-0002',
      senderId: member.id,
      recipientName: 'Recipient',
      recipientContact: '09170000099',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: '2026-06-19',
      preferredDeliveryDate: '2026-06-19',
      itemDescription: 'Item',
      assignedHub: 'makati',
      currentStatus: 'out_for_delivery',
      failedAttemptCount: 0,
    });
    await expect(
      service.rateBooking(member, order.id, { stars: 5 }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });
});
