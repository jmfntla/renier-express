import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { ClockService } from '../../common/clock/clock.service';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import {
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  logMailServiceProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryProofOfDeliveryRepositoryProvider,
  inMemoryProofOfPickupRepositoryProvider,
  inMemoryRatingRepositoryProvider,
  inMemoryReferenceCodeRepositoryProvider,
  inMemoryRiderLocationRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
  inMemoryUnitOfWorkProvider,
  inMemoryEncryptedArchiveRepositoryProvider,
} from '../../repositories/testing';
import {
  addDaysToDateKey,
  philippineDateKey,
  philippineMinutesOfDay,
} from '../../common/utils/philippine-time';
import { UploadService } from '../upload/upload.service';
import { SettingsService } from '../settings/settings.service';
import { AiService } from '../ai/ai.service';
import { ModelStorageService } from '../ai/model-storage.service';
import { BookingService } from './booking.service';
import { IntradayService } from './intraday.service';

/**
 * Regular and intra-day bookings must draw reference codes from one counter.
 * Intra-day used to number itself with COUNT(*) + 1 over the day's orders,
 * which the regular path's counter later handed out again; in Postgres that
 * hit orders_reference_code_key and every later regular booking that day
 * returned 500.
 */
describe('Booking reference codes', () => {
  let store: AppStore;
  let bookings: BookingService;
  let intraday: IntradayService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ isGlobal: true })],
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
        inMemoryProofOfPickupRepositoryProvider,
        inMemoryRatingRepositoryProvider,
        inMemoryReferenceCodeRepositoryProvider,
        inMemoryRiderLocationRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        inMemoryUnitOfWorkProvider,
        inMemoryEncryptedArchiveRepositoryProvider,
        NotificationService,
        logMailServiceProvider,
        SettingsService,
        AiService,
        ModelStorageService,
        { provide: RouteService, useValue: { optimize: jest.fn() } },
        {
          provide: UploadService,
          useValue: { createSignedUrl: jest.fn().mockResolvedValue(undefined) },
        },
        BookingService,
        IntradayService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    bookings = moduleRef.get(BookingService);
    intraday = moduleRef.get(IntradayService);

    // Keep the same-day cutoff one minute ahead of now so the intra-day
    // request is always still open, whatever hour the suite runs.
    const minutes = philippineMinutesOfDay(new Date()) + 1;
    store.setSystemConfig(
      'daily_cutoff_time',
      `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(
        minutes % 60,
      ).padStart(2, '0')}`,
    );

    // Intra-day needs a rider out on a route near the pickup.
    const rider = store.listRiderProfiles()[0];
    store.createBatch({
      batchDate: philippineDateKey(),
      assignedHub: 'makati',
      assignedRiderId: rider.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 0,
    });
    store.addRiderLocation({
      riderId: rider.id,
      latitude: 14.55,
      longitude: 121.045,
      recordedAt: new Date().toISOString(),
    });
  });

  function member() {
    return store.listProfiles().find((profile) => profile.role === 'member')!;
  }

  function regularDto() {
    return {
      pickupAddress: 'Pickup',
      pickupLat: 14.1,
      pickupLng: 121.1,
      dropoffAddress: 'Dropoff',
      dropoffLat: 14.5,
      dropoffLng: 121.0,
      recipientName: 'Receiver',
      recipientContact: '09170000099',
      preferredPickupDate: addDaysToDateKey(philippineDateKey(), 2),
      preferredDeliveryDate: addDaysToDateKey(philippineDateKey(), 3),
      itemDescription: 'Documents',
      itemLengthCm: 30,
      itemWidthCm: 20,
      itemHeightCm: 15,
      itemWeightKg: 1.5,
      paymentOnDelivery: false,
    };
  }

  it('gives an intra-day booking and the regular bookings after it distinct codes', async () => {
    const sameDay = await intraday.createIntraday(member(), {
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.045,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.05,
      itemDescription: 'Box',
      itemLengthCm: 30,
      itemWidthCm: 20,
      itemHeightCm: 15,
      itemWeightKg: 1.5,
    });
    const first = await bookings.createBooking(member(), regularDto());
    const second = await bookings.createBooking(member(), regularDto());

    const token = philippineDateKey().replace(/-/g, '');
    expect([
      sameDay.order.referenceCode,
      first.referenceCode,
      second.referenceCode,
    ]).toEqual([`RE-${token}-0001`, `RE-${token}-0002`, `RE-${token}-0003`]);
  });
});
