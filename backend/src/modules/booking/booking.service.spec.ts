import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import {
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryProofOfDeliveryRepositoryProvider,
  inMemoryProofOfPickupRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { BookingService } from './booking.service';
import { UploadService } from '../upload/upload.service';

describe('BookingService', () => {
  let store: AppStore;
  let service: BookingService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ isGlobal: true })],
      providers: [
        AppStore,
        inMemoryAiTrainingDataRepositoryProvider,
        inMemoryBatchRepositoryProvider,
        inMemoryNotificationRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryOrderStatusHistoryRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryProofOfDeliveryRepositoryProvider,
        inMemoryProofOfPickupRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        {
          provide: UploadService,
          useValue: {
            createSignedUrl: jest.fn().mockResolvedValue(undefined),
          },
        },
        BookingService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(BookingService);
  });

  it('creates an order, stops, and history', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const tomorrow = new Date();
    tomorrow.setDate(tomorrow.getDate() + 2);
    const nextDay = new Date();
    nextDay.setDate(nextDay.getDate() + 3);

    const result = await service.createBooking(member, {
      pickupAddress: 'Pickup',
      pickupLat: 14.1,
      pickupLng: 121.1,
      dropoffAddress: 'Dropoff',
      dropoffLat: 14.5,
      dropoffLng: 121.0,
      recipientName: 'Receiver',
      recipientContact: '09170000099',
      preferredPickupDate: tomorrow.toISOString(),
      preferredDeliveryDate: nextDay.toISOString(),
      itemDescription: 'Documents',
      itemPhotoPath: 'item-photos/order-1/sample.jpg',
      paymentOnDelivery: true,
      codAmount: 1500,
    });

    expect(result.referenceCode).toContain('RE-');
    expect(result.itemPhotoPath).toBe('item-photos/order-1/sample.jpg');
    expect(result.paymentOnDelivery).toBe(true);
    expect(result.codAmount).toBe(1500);
    expect(result.deliveryFeeAmount).toBe(100);
    expect(result.totalCollectionAmount).toBe(1600);
    expect(
      store.listStops().filter((stop) => stop.orderId === result.id),
    ).toHaveLength(2);
    expect(store.listOrderHistory(result.id).at(-1)?.toStatus).toBe(
      'confirmed',
    );
  });
});
