import { UnitOfWork } from '../../repositories/unit-of-work';
import { StopRepository } from '../../repositories/stop.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import { Stop } from '../../store/types';
import { Test } from '@nestjs/testing';
import { BadRequestException } from '@nestjs/common';
import {
  ItemHandlingDto,
  ITEM_DIMENSION_MAX_CM,
  ITEM_WEIGHT_MAX_KG,
} from './dto/item-handling.dto';
import { ClockService } from '../../common/clock/clock.service';
import { runWithRequestContext } from '../../common/request-context';
import { ConfigModule } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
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
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
  inMemoryRiderLocationRepositoryProvider,
  inMemoryReferenceCodeRepositoryProvider,
  inMemoryUnitOfWorkProvider,
  inMemoryEncryptedArchiveRepositoryProvider,
} from '../../repositories/testing';
import { BookingService } from './booking.service';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import { RENIER_EXPRESS_COVERAGE_MESSAGE } from '../../common/utils/coverage-zone';
import { SAME_ADDRESS_MESSAGE } from '../../common/utils/distinct-addresses';
import { UploadService } from '../upload/upload.service';
import { SettingsService } from '../settings/settings.service';
import { AiService } from '../ai/ai.service';
import { ModelStorageService } from '../ai/model-storage.service';

describe('BookingService', () => {
  let store: AppStore;
  let service: BookingService;
  let aiService: AiService;
  let notifications: NotificationService;
  let unitOfWork: UnitOfWork;
  let stopRepository: StopRepository;
  let orderRepository: OrderRepository;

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
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        inMemoryRiderLocationRepositoryProvider,
        inMemoryReferenceCodeRepositoryProvider,
        inMemoryUnitOfWorkProvider,
        inMemoryEncryptedArchiveRepositoryProvider,
        NotificationService,
        logMailServiceProvider,
        SettingsService,
        AiService,
        ModelStorageService,
        {
          provide: UploadService,
          useValue: {
            createSignedUrl: jest.fn().mockResolvedValue(undefined),
          },
        },
        BookingService,
      ],
    }).compile();

    unitOfWork = moduleRef.get(UnitOfWork);
    stopRepository = moduleRef.get(StopRepository);
    orderRepository = moduleRef.get(OrderRepository);
    store = moduleRef.get(AppStore);
    service = moduleRef.get(BookingService);
    aiService = moduleRef.get(AiService);
    notifications = moduleRef.get(NotificationService);
  });

  const bookingDto = () => {
    const tomorrow = new Date();
    tomorrow.setDate(tomorrow.getDate() + 2);
    const nextDay = new Date();
    nextDay.setDate(nextDay.getDate() + 3);
    return {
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
      itemLengthCm: 30,
      itemWidthCm: 20,
      itemHeightCm: 15,
      itemWeightKg: 1.5,
      itemPhotoPath: 'item-photos/order-1/sample.jpg',
      paymentOnDelivery: true,
      codAmount: 1500,
    };
  };

  // The reschedule cases assert on the gap between the two dates, so they pin
  // both to Philippine date keys instead of UTC instants.
  const rescheduleDto = () => ({
    ...bookingDto(),
    preferredPickupDate: addDaysToDateKey(philippineDateKey(), 2),
    preferredDeliveryDate: addDaysToDateKey(philippineDateKey(), 3),
  });

  it('creates an order, stops, and history', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const result = await service.createBooking(member, bookingDto());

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

  it('includes the confirmed status and order id in booking notifications', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const notify = jest.spyOn(notifications, 'notify');

    const result = await service.createBooking(member, bookingDto());

    expect(notify).toHaveBeenCalledWith(
      member.id,
      'Booking confirmed',
      `Your booking ${result.referenceCode} is confirmed.`,
      { orderId: result.id, status: 'confirmed' },
      false,
      'booking',
    );
  });

  it('records a Prophet demand training row on booking confirmation', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const result = await service.createBooking(member, bookingDto());

    const row = store
      .listAiTrainingData()
      .find((entry) => entry.orderId === result.id);
    expect(row).toBeDefined();
    expect(row!.bookingDate).toBe(result.preferredDeliveryDate);
    expect(row!.bookingCountForDate).toBeGreaterThanOrEqual(1);
    // Demand-only row: no delivery features or ETA label yet.
    expect(row!.actualDeliveryDurationMinutes).toBeUndefined();
    expect(row!.distanceKm).toBeUndefined();
  });

  it('derives the delivery fee from configurable settings (single source)', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    store.setSystemConfig('delivery_fee_php', 175);

    const result = await service.createBooking(member, bookingDto());

    expect(result.deliveryFeeAmount).toBe(175);
    expect(result.totalCollectionAmount).toBe(1675);
  });

  it('rejects next-day pickups placed after the daily cutoff', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    // A midnight cutoff means every booking attempt is past the cutoff, so
    // the earliest bookable pickup date is the day after tomorrow.
    store.setSystemConfig('daily_cutoff_time', '00:00');

    const tomorrow = addDaysToDateKey(philippineDateKey(), 1);
    const dto = {
      ...bookingDto(),
      preferredPickupDate: tomorrow,
      preferredDeliveryDate: tomorrow,
    };

    await expect(service.createBooking(member, dto)).rejects.toThrow(/cutoff/);
  });

  it('accepts pickups on the deferred date after the cutoff', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    store.setSystemConfig('daily_cutoff_time', '00:00');

    // Two days out is exactly the post-cutoff earliest bookable date.
    const dto = {
      ...bookingDto(),
      preferredPickupDate: addDaysToDateKey(philippineDateKey(), 2),
      preferredDeliveryDate: addDaysToDateKey(philippineDateKey(), 3),
    };
    const result = await service.createBooking(member, dto);
    expect(result.referenceCode).toContain('RE-');
  });

  it('exempts an untagged seeding run from the earliest-pickup rule', async () => {
    // The exemption used to be granted on the run tag alone. A
    // live-visibility seeding run carries no tag, so it was refused for every
    // same-day booking it tried — and since only days at or before the
    // simulated "today" get operated on, the run produced no settled history,
    // no batches and no proofs while reporting success.
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const today = () => ({
      ...bookingDto(),
      preferredPickupDate: philippineDateKey(),
      preferredDeliveryDate: philippineDateKey(),
    });

    await expect(service.createBooking(member, today())).rejects.toThrow(
      /at least tomorrow/,
    );

    const seeded = await runWithRequestContext({ seeding: true }, () =>
      service.createBooking(member, today()),
    );
    expect(seeded.referenceCode).toContain('RE-');

    // Still granted on the tag too, which is how the e2e and QA suites build
    // a same-day scenario over HTTP. Reachable only while simulation is
    // enabled: the middleware that reads the header is gated on the flag.
    const tagged = await runWithRequestContext(
      { testRunId: 'sim-over-http' },
      () => service.createBooking(member, today()),
    );
    expect(tagged.referenceCode).toContain('RE-');
  });

  it('rejects bookings outside the Renier Express coverage area', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    await expect(
      service.createBooking(member, {
        ...bookingDto(),
        dropoffAddress: 'Baguio City',
        dropoffLat: 16.4023,
        dropoffLng: 120.596,
      }),
    ).rejects.toThrow(RENIER_EXPRESS_COVERAGE_MESSAGE);
  });

  it('refuses a booking whose pickup and delivery are the same address', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    await expect(
      service.createBooking(member, {
        ...bookingDto(),
        pickupAddress: '12 Rizal St., Bacoor, Cavite',
        dropoffAddress: '12  rizal st   Bacoor  Cavite',
      }),
    ).rejects.toThrow(SAME_ADDRESS_MESSAGE);
  });

  it('refuses a booking whose pins land on one doorstep under two names', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const dto = bookingDto();

    // Different text, same building: a member who picked the same pin twice
    // and let the reverse geocoder word it two ways.
    await expect(
      service.createBooking(member, {
        ...dto,
        dropoffAddress: 'Unit 4, the same building',
        dropoffLat: dto.pickupLat + 0.0001,
        dropoffLng: dto.pickupLng + 0.0001,
      }),
    ).rejects.toThrow(SAME_ADDRESS_MESSAGE);
  });

  it('allows two nearby but distinct addresses', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const dto = bookingDto();

    // ~110 m apart: neighbouring buildings still book cleanly.
    await expect(
      service.createBooking(member, {
        ...dto,
        dropoffAddress: 'The house next door',
        dropoffLat: dto.pickupLat + 0.001,
        dropoffLng: dto.pickupLng,
      }),
    ).resolves.toMatchObject({ currentStatus: 'confirmed' });
  });

  it('stores declared parcel handling with the order', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const result = await service.createBooking(member, {
      ...bookingDto(),
      itemLengthCm: 30,
      itemWidthCm: 20,
      itemHeightCm: 15,
      itemWeightKg: 1.5,
      isFragile: true,
      handlingNotes: 'Glass inside',
    });

    expect(result.itemLengthCm).toBe(30);
    expect(result.itemWeightKg).toBe(1.5);
    expect(result.isFragile).toBe(true);
    expect(result.isPerishable).toBe(false);
    expect(result.keepUpright).toBe(false);
    expect(result.handlingNotes).toBe('Glass inside');
  });

  it('preserves whole-gram precision in booking creation', async () => {
    const member = store.listProfiles().find(profile => profile.role === 'member')!;
    const result = await service.createBooking(member, { ...bookingDto(), itemWeightKg: 1.255 });
    expect(result.itemWeightKg).toBe(1.255);
  });

  it('defaults undeclared handling flags to false on a measured parcel', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const result = await service.createBooking(member, bookingDto());
    expect(result.itemLengthCm).toBe(30);
    expect(result.itemWeightKg).toBe(1.5);
    expect(result.isFragile).toBe(false);
    expect(result.isPerishable).toBe(false);
    expect(result.keepUpright).toBe(false);
  });

  const invalidMeasurements: [keyof ItemHandlingDto, unknown, string][] = [];
  for (const [field, label, minimum, maximum, unit] of [
    ['itemLengthCm', 'Length', 0.1, ITEM_DIMENSION_MAX_CM, 'cm'],
    ['itemWidthCm', 'Width', 0.1, ITEM_DIMENSION_MAX_CM, 'cm'],
    ['itemHeightCm', 'Height', 0.1, ITEM_DIMENSION_MAX_CM, 'cm'],
    ['itemWeightKg', 'Weight', 0.01, ITEM_WEIGHT_MAX_KG, 'kg'],
  ] as const) {
    for (const value of [undefined, null, '', '   ']) {
      invalidMeasurements.push([field, value, `${label} is required.`]);
    }
    for (const value of [NaN, Infinity, -Infinity, true, 'bad', unit === 'kg' ? 1.0001 : 1.001]) {
      invalidMeasurements.push([
        field,
        value,
        `${label} must be a number with at most ${unit === 'kg' ? 3 : 2} decimal places.`,
      ]);
    }
    invalidMeasurements.push([
      field,
      0,
      `${label} must be at least ${minimum} ${unit}.`,
    ]);
    invalidMeasurements.push([
      field,
      maximum + 0.01,
      unit === 'kg'
        ? `Weight can be at most ${ITEM_WEIGHT_MAX_KG} kg.`
        : `Each side can be at most ${ITEM_DIMENSION_MAX_CM} cm.`,
    ]);
  }

  describe.each(['member', 'admin'] as const)(
    '%s internal creation parcel validation',
    (role) => {
      const create = (
        user: Parameters<BookingService['createBooking']>[0],
        dto: Parameters<BookingService['createBooking']>[1],
      ) =>
        role === 'admin'
          ? service.createAdminBooking(user, dto)
          : service.createBooking(user, dto);

      it.each(invalidMeasurements)(
        'rejects %s=%p with the DTO message',
        async (field, value, message) => {
          const user = store
            .listProfiles()
            .find((profile) => profile.role === role)!;
          const orderCount = store.listOrders().length;
          await expect(
            create(user, { ...bookingDto(), [field]: value }),
          ).rejects.toThrow(new BadRequestException(message));
          expect(store.listOrders()).toHaveLength(orderCount);
        },
      );

      it('rejects a wholly undeclared parcel', async () => {
        const user = store
          .listProfiles()
          .find((profile) => profile.role === role)!;
        await expect(
          create(user, {
            ...bookingDto(),
            itemLengthCm: undefined,
            itemWidthCm: undefined,
            itemHeightCm: undefined,
            itemWeightKg: undefined,
          } as unknown as Parameters<typeof create>[1]),
        ).rejects.toThrow(new BadRequestException('Length is required.'));
      });

      it.each([
        {
          itemLengthCm: 0.1,
          itemWidthCm: 0.1,
          itemHeightCm: 0.1,
          itemWeightKg: 0.01,
        },
        {
          itemLengthCm: ITEM_DIMENSION_MAX_CM,
          itemWidthCm: ITEM_DIMENSION_MAX_CM,
          itemHeightCm: ITEM_DIMENSION_MAX_CM,
          itemWeightKg: ITEM_WEIGHT_MAX_KG,
        },
      ])('accepts the inclusive parcel boundaries %p', async (handling) => {
        const user = store
          .listProfiles()
          .find((profile) => profile.role === role)!;
        await expect(
          create(user, { ...bookingDto(), ...handling }),
        ).resolves.toMatchObject(handling);
      });
    },
  );

  it('cancels a batched order and removes its stops from the batch', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;

    const order = await service.createBooking(member, bookingDto());

    const batch = store.createBatch({
      batchDate: order.preferredDeliveryDate.slice(0, 10),
      assignedHub: 'bulacan',
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: 2,
    });

    const orderStops = store
      .listStops()
      .filter((stop) => stop.orderId === order.id);
    for (const stop of orderStops) {
      store.saveStop({ ...stop, batchId: batch.id, routeSequenceIndex: 0 });
    }

    store.saveOrder({ ...store.getOrder(order.id)!, currentStatus: 'batched' });

    const cancelled = await service.cancelBooking(admin, order.id);

    expect(cancelled.currentStatus).toBe('cancelled');

    const stopsAfter = store
      .listStops()
      .filter((stop) => stop.orderId === order.id);
    for (const stop of stopsAfter) {
      expect(stop.batchId).toBeUndefined();
      expect(stop.routeSequenceIndex).toBeUndefined();
    }

    const batchAfter = store.getBatch(batch.id)!;
    expect(batchAfter.stopCount).toBe(0);
  });

  it('reschedules a confirmed booking to a new date and re-confirms it', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, rescheduleDto());
    const pickupDateKey = order.preferredPickupDate;
    const newDateKey = addDaysToDateKey(philippineDateKey(), 10);

    const result = await service.rescheduleBooking(
      member,
      order.id,
      newDateKey,
    );

    expect(result.currentStatus).toBe('confirmed');
    expect(result.preferredDeliveryDate).toBe(newDateKey);
    // Reschedule moves the delivery leg only; this pickup still fits.
    expect(result.preferredPickupDate).toBe(pickupDateKey);

    const history = store.listOrderHistory(order.id).map((h) => h.toStatus);
    expect(history).toContain('rescheduled');
    expect(history.at(-1)).toBe('confirmed');

    const stops = store.listStops().filter((stop) => stop.orderId === order.id);
    expect(stops.find((stop) => stop.type === 'pickup')!.scheduledDate).toBe(
      pickupDateKey,
    );
    const deliveryStop = stops.find((stop) => stop.type === 'delivery')!;
    expect(deliveryStop.scheduledDate).toBe(newDateKey);
    expect(deliveryStop.batchId).toBeUndefined();
  });

  it('leaves an unmoved pickup stop attached to its batch', async () => {
    const { member, order, pickup } = await editableFixture();
    const batch = attach(pickup, true);
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'assigned',
    });
    const history = store.listOrderHistory(order.id);
    await expect(
      service.rescheduleBookingLegs(member, order.id, { pickupDate: day(4) }),
    ).rejects.toThrow('Pickup');
    const result = await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });
    expect(result.currentStatus).toBe('assigned');
    expect(store.getStop(pickup.id)).toMatchObject({
      batchId: batch.id,
      routeSequenceIndex: 7,
    });
    expect(store.getBatch(batch.id)).toEqual(batch);
    expect(store.listOrderHistory(order.id)).toEqual(history);
    expect(result.editability).toEqual({
      pickup: { locked: true, reason: 'batched' },
      delivery: { locked: false, reason: null },
    });
    expect(STATUS_TRANSITIONS[result.currentStatus]).toContain(
      'out_for_pickup',
    );
    expect(STATUS_TRANSITIONS.out_for_pickup).toContain('picked_up');
  });

  it('leaves a locked stop alone when its date has drifted from the order', async () => {
    const { member, order, pickup } = await editableFixture();
    const batch = attach(pickup, true);
    const drifted = day(1);
    store.saveStop({ ...store.getStop(pickup.id)!, scheduledDate: drifted });
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'assigned',
    });

    await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });

    expect(store.getStop(pickup.id)).toMatchObject({
      batchId: batch.id,
      scheduledDate: drifted,
    });
  });

  it('returns a delivery-phase order to batching when its draft stop moves', async () => {
    const { member, order, pickup, delivery } = await editableFixture();
    attach(pickup, true);
    attach(delivery, false);
    store.saveStop({ ...store.getStop(pickup.id)!, isCompleted: true });
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'batched',
    });

    const result = await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });

    // A completed pickup on a confirmed batch is history, not pending work.
    expect(result.currentStatus).toBe('confirmed');
    expect(store.getStop(delivery.id)!.batchId).toBeUndefined();
  });

  it('records both dates when a reschedule re-enters batching', async () => {
    const { member, order } = await editableFixture();

    await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });

    const remarks = store
      .listOrderHistory(order.id)
      .map((entry) => entry.remarks);
    expect(remarks).toContain(
      `Rescheduled: pickup ${order.preferredPickupDate}, delivery ${day(8)}`,
    );
  });

  it('keeps the original pickup date when the parcel was already collected', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, rescheduleDto());
    const collectedOn = addDaysToDateKey(philippineDateKey(), -3);
    const pickupStop = store
      .listStops()
      .find((stop) => stop.orderId === order.id && stop.type === 'pickup')!;

    store.saveStop({
      ...pickupStop,
      scheduledDate: collectedOn,
      isCompleted: true,
      completedAt: new Date().toISOString(),
    });
    store.saveOrder({
      ...store.getOrder(order.id)!,
      preferredPickupDate: collectedOn,
      currentStatus: 'failed_attempt',
      failedAttemptCount: 1,
    });

    const newDateKey = addDaysToDateKey(philippineDateKey(), 5);
    const result = await service.rescheduleBooking(
      member,
      order.id,
      newDateKey,
    );

    expect(result.preferredDeliveryDate).toBe(newDateKey);
    expect(result.preferredPickupDate).toBe(collectedOn);
    expect(result.failedAttemptCount).toBe(0);

    const pickupAfter = store.getStop(pickupStop.id)!;
    expect(pickupAfter.scheduledDate).toBe(collectedOn);
    expect(pickupAfter.isCompleted).toBe(true);
  });

  it('pulls the pickup back when the new delivery date lands before it', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, rescheduleDto());
    const newDateKey = addDaysToDateKey(philippineDateKey(), 1);

    const result = await service.rescheduleBooking(
      member,
      order.id,
      newDateKey,
    );

    // delivery >= pickup, so an earlier delivery drags the pickup with it.
    expect(result.preferredDeliveryDate).toBe(newDateKey);
    expect(result.preferredPickupDate).toBe(newDateKey);

    const stops = store.listStops().filter((stop) => stop.orderId === order.id);
    for (const stop of stops) {
      expect(stop.scheduledDate).toBe(newDateKey);
    }
  });

  it('pulls a stale past pickup date forward to today', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, rescheduleDto());
    const stalePickup = addDaysToDateKey(philippineDateKey(), -2);
    const pickupStop = store
      .listStops()
      .find((stop) => stop.orderId === order.id && stop.type === 'pickup')!;

    store.saveStop({ ...pickupStop, scheduledDate: stalePickup });
    store.saveOrder({
      ...store.getOrder(order.id)!,
      preferredPickupDate: stalePickup,
    });

    const newDateKey = addDaysToDateKey(philippineDateKey(), 6);
    const result = await service.rescheduleBooking(
      member,
      order.id,
      newDateKey,
    );

    // A stop left on a past date is never picked up, because batch generation
    // matches the date exactly.
    const todayKey = philippineDateKey();
    expect(result.preferredPickupDate).toBe(todayKey);
    expect(result.preferredDeliveryDate).toBe(newDateKey);
    expect(store.getStop(pickupStop.id)!.scheduledDate).toBe(todayKey);
  });

  it('rejects rescheduling a delivered booking', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, bookingDto());
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'delivered',
    });

    const newDate = new Date();
    newDate.setDate(newDate.getDate() + 10);

    await expect(
      service.rescheduleBooking(member, order.id, newDate.toISOString()),
    ).rejects.toThrow('can no longer be rescheduled');
  });

  it('cancels an assigned order and removes its stops from the batch', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;

    const order = await service.createBooking(member, bookingDto());

    const batch = store.createBatch({
      batchDate: order.preferredDeliveryDate.slice(0, 10),
      assignedHub: 'bulacan',
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 4,
      assignedRiderId: 'some-rider',
    });

    const otherStop = store.createStop({
      orderId: 'other-order-id',
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate.slice(0, 10),
      address: 'Other Address',
      latitude: 14.6,
      longitude: 121.0,
      contactName: 'Other',
      contactNumber: '09170000011',
      assignedHub: 'bulacan',
      isCompleted: false,
      isPriority: false,
      batchId: batch.id,
      routeSequenceIndex: 2,
    });
    const anotherStop = store.createStop({
      orderId: 'other-order-id',
      type: 'pickup',
      scheduledDate: order.preferredDeliveryDate.slice(0, 10),
      address: 'Other Pickup',
      latitude: 14.6,
      longitude: 121.1,
      contactName: 'Other Sender',
      contactNumber: '09170000012',
      assignedHub: 'bulacan',
      isCompleted: false,
      isPriority: false,
      batchId: batch.id,
      routeSequenceIndex: 3,
    });

    const orderStops = store
      .listStops()
      .filter((stop) => stop.orderId === order.id);
    for (const stop of orderStops) {
      store.saveStop({ ...stop, batchId: batch.id, routeSequenceIndex: 0 });
    }

    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'assigned',
    });

    const cancelled = await service.cancelBooking(admin, order.id);
    expect(cancelled.currentStatus).toBe('cancelled');

    const cancelledStops = store
      .listStops()
      .filter((stop) => stop.orderId === order.id);
    for (const stop of cancelledStops) {
      expect(stop.batchId).toBeUndefined();
    }

    expect(store.getStop(otherStop.id)!.batchId).toBe(batch.id);
    expect(store.getStop(anotherStop.id)!.batchId).toBe(batch.id);

    const batchAfter = store.getBatch(batch.id)!;
    expect(batchAfter.stopCount).toBe(2);
    expect(batchAfter.isRouteOptimized).toBe(false);
  });

  it('cancels an order_placed booking as a member', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const order = await service.createBooking(member, bookingDto());
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'order_placed',
    });

    const cancelled = await service.cancelBooking(member, order.id);
    expect(cancelled.currentStatus).toBe('cancelled');
  });

  it.each(['batched', 'assigned'] as const)(
    'refuses member cancellation of a %s order without changing its batch',
    async (status) => {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;
      const order = await service.createBooking(member, bookingDto());
      const orderStops = store
        .listStops()
        .filter((stop) => stop.orderId === order.id);
      const batch = store.createBatch({
        batchDate: order.preferredDeliveryDate.slice(0, 10),
        assignedHub: 'bulacan',
        clusterLabel: 0,
        isManuallyCreated: false,
        isConfirmed: status === 'assigned',
        isRouteOptimized: true,
        stopCount: orderStops.length,
      });
      for (const stop of orderStops) {
        store.saveStop({ ...stop, batchId: batch.id, routeSequenceIndex: 0 });
      }
      store.saveOrder({ ...store.getOrder(order.id)!, currentStatus: status });

      await expect(service.cancelBooking(member, order.id)).rejects.toThrow(
        new BadRequestException('Booking can no longer be cancelled'),
      );

      expect(store.getOrder(order.id)!.currentStatus).toBe(status);
      for (const stop of orderStops) {
        expect(store.getStop(stop.id)!.batchId).toBe(batch.id);
        expect(store.getStop(stop.id)!.routeSequenceIndex).toBe(0);
      }
      expect(store.getBatch(batch.id)!).toEqual(batch);
    },
  );

  it('rejects cancellation after pickup', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, bookingDto());
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'picked_up',
    });

    await expect(service.cancelBooking(member, order.id)).rejects.toThrow(
      'Booking can no longer be cancelled',
    );
  });

  it('still cancels confirmed orders without batch side effects', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = await service.createBooking(member, bookingDto());

    const cancelled = await service.cancelBooking(member, order.id);
    expect(cancelled.currentStatus).toBe('cancelled');

    const stops = store.listStops().filter((stop) => stop.orderId === order.id);
    for (const stop of stops) {
      expect(stop.batchId).toBeUndefined();
    }
  });

  it('allows a rider to view an order they submitted pickup proof for', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderProfile = store.listRiderProfiles()[0];
    const rider = store.getProfile(riderProfile.profileId)!;
    const order = await service.createBooking(member, bookingDto());
    const pickupStop = store
      .listStops()
      .find((stop) => stop.orderId === order.id && stop.type === 'pickup')!;

    store.createProofOfPickup({
      orderId: order.id,
      stopId: pickupStop.id,
      riderId: riderProfile.id,
      photoPath: `${order.id}/${pickupStop.id}.jpg`,
      capturedAt: new Date().toISOString(),
    });

    const detail = await service.getBooking(rider, order.id);
    expect(detail.id).toBe(order.id);
    expect(detail.pickupProof?.riderId).toBe(riderProfile.id);
  });

  it('allows the assigned rider to view an active booking before proof exists', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const riderProfile = store.listRiderProfiles()[0];
    const rider = store.getProfile(riderProfile.profileId)!;
    const order = await service.createBooking(member, bookingDto());
    const batch = store.createBatch({
      batchDate: order.preferredPickupDate.slice(0, 10),
      assignedHub: order.assignedHub,
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 2,
    });

    const orderStops = store
      .listStops()
      .filter((stop) => stop.orderId === order.id);
    for (const [index, stop] of orderStops.entries()) {
      store.saveStop({
        ...stop,
        batchId: batch.id,
        routeSequenceIndex: index,
      });
    }

    await expect(service.getBooking(rider, order.id)).resolves.toMatchObject({
      id: order.id,
    });
  });

  it('hides order details from riders who did not submit proof', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const rider = store.getProfile(store.listRiderProfiles()[0].profileId)!;
    const order = await service.createBooking(member, bookingDto());

    await expect(service.getBooking(rider, order.id)).rejects.toThrow(
      'Booking not found',
    );
  });
  describe('daily delivery capacity', () => {
    // Fills the delivery date named by `bookingDto()` right up to `limit`.
    const fillDate = async (limit: number) => {
      const member = store
        .listProfiles()
        .find((profile) => profile.role === 'member')!;
      store.setSystemConfig('daily_capacity_limit', limit);

      const orders: Awaited<ReturnType<BookingService['createBooking']>>[] = [];
      for (let i = 0; i < limit; i += 1) {
        orders.push(await service.createBooking(member, bookingDto()));
      }
      return { member, orders };
    };

    it('rejects a booking once the date is at capacity', async () => {
      const { member } = await fillDate(3);

      await expect(service.createBooking(member, bookingDto())).rejects.toThrow(
        'Selected delivery date is at capacity',
      );
    });

    it('frees exactly one slot when an order on a full date is cancelled', async () => {
      const { member, orders } = await fillDate(3);

      await service.cancelBooking(member, orders[0].id);

      // The cancelled slot is bookable again...
      const replacement = await service.createBooking(member, bookingDto());
      expect(replacement.referenceCode).toContain('RE-');

      // ...and exactly one, not two: the date is full again straight after.
      await expect(service.createBooking(member, bookingDto())).rejects.toThrow(
        'Selected delivery date is at capacity',
      );
    });

    it('reports used capacity as the live orders on the date', async () => {
      const { member, orders } = await fillDate(3);
      const date = orders[0].preferredDeliveryDate;

      await expect(aiService.getCapacity(date)).resolves.toMatchObject({
        usedCapacity: 3,
        remainingCapacity: 0,
      });

      await service.cancelBooking(member, orders[0].id);

      await expect(aiService.getCapacity(date)).resolves.toMatchObject({
        usedCapacity: 2,
        remainingCapacity: 1,
      });
    });

    it('lets a reschedule onto a date a cancellation just freed', async () => {
      const { member, orders } = await fillDate(3);
      const fullDate = orders[0].preferredDeliveryDate;

      const other = await service.createBooking(member, {
        ...bookingDto(),
        preferredPickupDate: addDaysToDateKey(philippineDateKey(), 4),
        preferredDeliveryDate: addDaysToDateKey(philippineDateKey(), 5),
      });

      await expect(
        service.rescheduleBooking(member, other.id, fullDate),
      ).rejects.toThrow('Selected delivery date is at capacity');

      await service.cancelBooking(member, orders[0].id);

      await expect(
        service.rescheduleBooking(member, other.id, fullDate),
      ).resolves.toMatchObject({ preferredDeliveryDate: fullDate });
    });
  });
  const day = (offset: number) => addDaysToDateKey(philippineDateKey(), offset);
  const editableFixture = async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const order = await service.createBooking(member, rescheduleDto());
    return {
      member,
      order,
      pickup: order.pickupStop!,
      delivery: order.deliveryStop!,
    };
  };
  const attach = (stop: Stop, confirmed: boolean) => {
    const batch = store.createBatch({
      batchDate: stop.scheduledDate,
      assignedHub: stop.assignedHub,
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: confirmed,
      isRouteOptimized: true,
      stopCount: 1,
    });
    store.saveStop({ ...stop, batchId: batch.id, routeSequenceIndex: 7 });
    return batch;
  };

  it('moves both unbatched legs in one request', async () => {
    const { member, order } = await editableFixture();
    const result = await service.rescheduleBookingLegs(member, order.id, {
      pickupDate: day(4),
      deliveryDate: day(5),
    });
    expect(result).toMatchObject({
      preferredPickupDate: day(4),
      preferredDeliveryDate: day(5),
      pickupStop: { scheduledDate: day(4) },
      deliveryStop: { scheduledDate: day(5) },
    });
  });

  it('rejects a delivery on a confirmed batch without writes', async () => {
    const { member, order, delivery } = await editableFixture();
    attach(delivery, true);
    const before = store.getOrder(order.id);
    await expect(
      service.rescheduleBookingLegs(member, order.id, { deliveryDate: day(8) }),
    ).rejects.toThrow('Delivery');
    expect(store.getOrder(order.id)).toEqual(before);
    expect(store.getStop(delivery.id)!.scheduledDate).toBe(
      delivery.scheduledDate,
    );
  });

  it('moves a draft pickup and refreshes the draft', async () => {
    const { member, order, pickup } = await editableFixture();
    const batch = attach(pickup, false);
    await service.rescheduleBookingLegs(member, order.id, {
      pickupDate: day(3),
    });
    expect(store.getStop(pickup.id)).toMatchObject({ scheduledDate: day(3) });
    expect(store.getStop(pickup.id)!.batchId).toBeUndefined();
    expect(store.getStop(pickup.id)!.routeSequenceIndex).toBeUndefined();
    expect(store.getBatch(batch.id)).toMatchObject({
      stopCount: 0,
      isRouteOptimized: false,
    });
  });

  it.each([
    'out_for_pickup',
    'picked_up',
    'in_transit',
    'arrived_at_hub',
  ] as const)(
    'moves delivery during %s without a status history row',
    async (status) => {
      const { member, order } = await editableFixture();
      store.saveOrder({ ...store.getOrder(order.id)!, currentStatus: status });
      const history = store.listOrderHistory(order.id);
      const result = await service.rescheduleBookingLegs(member, order.id, {
        deliveryDate: day(8),
      });
      expect(result.preferredDeliveryDate).toBe(day(8));
      expect(result.currentStatus).toBe(status);
      expect(store.listOrderHistory(order.id)).toEqual(history);
    },
  );

  it('rebooks failed delivery despite its confirmed batch id', async () => {
    const { member, order, delivery } = await editableFixture();
    const batch = attach(delivery, true);
    store.saveOrder({
      ...store.getOrder(order.id)!,
      currentStatus: 'failed_attempt',
      failedAttemptCount: 2,
    });
    const result = await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });
    expect(result).toMatchObject({
      preferredDeliveryDate: day(8),
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
    });
    expect(result.deliveryStop!.batchId).toBeUndefined();
    expect(store.getBatch(batch.id)!.stopCount).toBe(0);
    expect(
      store
        .listOrderHistory(order.id)
        .slice(-2)
        .map((row) => row.toStatus),
    ).toEqual(['rescheduled', 'confirmed']);
  });

  it.each(['legacy', 'legs'])(
    'rejects delivery before a locked pickup in the %s form',
    async (form) => {
      const { member, order, pickup } = await editableFixture();
      attach(pickup, true);
      const before = store.getOrder(order.id);
      await expect(
        form === 'legacy'
          ? service.rescheduleBooking(member, order.id, day(1))
          : service.rescheduleBookingLegs(member, order.id, {
              deliveryDate: day(1),
            }),
      ).rejects.toThrow('on or after pickup');
      expect(store.getOrder(order.id)).toEqual(before);
    },
  );

  it('allows pickup-only moves on a full delivery day without reserving capacity', async () => {
    const { member, order } = await editableFixture();
    store.setSystemConfig('daily_capacity_limit', 1);
    const capacity = jest.spyOn(aiService, 'getEffectiveDailyCapacity');
    const result = await service.rescheduleBookingLegs(member, order.id, {
      pickupDate: order.preferredDeliveryDate,
    });
    expect(result.preferredPickupDate).toBe(order.preferredDeliveryDate);
    expect(result.preferredDeliveryDate).toBe(order.preferredDeliveryDate);
    expect(capacity).not.toHaveBeenCalled();
  });

  it('rejects pickup earlier than the earliest bookable date', async () => {
    const { member, order } = await editableFixture();
    await expect(
      service.rescheduleBookingLegs(member, order.id, { pickupDate: day(0) }),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(store.getOrder(order.id)!.preferredPickupDate).toBe(
      order.preferredPickupDate,
    );
  });

  it.each([
    'delivered',
    'cancelled',
    'returned_to_sender',
    'rescheduled',
    'order_placed',
  ] as const)('rejects every edit for %s', async (status) => {
    const { member, order } = await editableFixture();
    store.saveOrder({ ...store.getOrder(order.id)!, currentStatus: status });
    for (const dto of [{ pickupDate: day(3) }, { deliveryDate: day(8) }]) {
      await expect(
        service.rescheduleBookingLegs(member, order.id, dto),
      ).rejects.toBeInstanceOf(BadRequestException);
    }
    await expect(
      service.rescheduleBooking(member, order.id, day(8)),
    ).rejects.toBeInstanceOf(BadRequestException);
    for (const dto of [
      { pickupContactName: 'New Sender' },
      { deliveryContactName: 'New Recipient' },
    ]) {
      await expect(
        service.updateBookingContacts(member, order.id, dto),
      ).rejects.toBeInstanceOf(BadRequestException);
    }
  });

  it('updates stop contacts and the delivery order copy without changing the profile', async () => {
    const { member, order, pickup, delivery } = await editableFixture();
    const before = { ...store.getOrder(order.id)! };
    const profile = { ...store.getProfile(member.id)! };
    await service.updateBookingContacts(member, order.id, {
      pickupContactName: 'New Sender',
      pickupContactNumber: '09171112222',
    });
    expect(store.getStop(pickup.id)).toMatchObject({
      contactName: 'New Sender',
      contactNumber: '09171112222',
    });
    expect(store.getOrder(order.id)).toEqual(before);
    const result = await service.updateBookingContacts(member, order.id, {
      deliveryContactName: 'New Recipient',
      deliveryContactNumber: '09173334444',
    });
    expect(result).toMatchObject({
      recipientName: 'New Recipient',
      recipientContact: '09173334444',
    });
    expect(store.getStop(delivery.id)).toMatchObject({
      contactName: 'New Recipient',
      contactNumber: '09173334444',
    });
    expect(store.getProfile(member.id)).toEqual(profile);
  });

  it.each(['pickup', 'delivery'] as const)(
    'rejects mixed contacts atomically when %s is locked',
    async (leg) => {
      const { member, order, pickup, delivery } = await editableFixture();
      attach(leg === 'pickup' ? pickup : delivery, true);
      const before = store
        .listStops()
        .filter((stop) => stop.orderId === order.id);
      const beforeOrder = store.getOrder(order.id);
      await expect(
        service.updateBookingContacts(member, order.id, {
          pickupContactName: 'New Sender',
          deliveryContactName: 'New Recipient',
        }),
      ).rejects.toThrow(leg === 'pickup' ? 'Pickup' : 'Delivery');
      expect(
        store.listStops().filter((stop) => stop.orderId === order.id),
      ).toEqual(before);
      expect(store.getOrder(order.id)).toEqual(beforeOrder);
    },
  );

  it('hides another member booking on both edit endpoints', async () => {
    const { member, order } = await editableFixture();
    const other = { ...member, id: 'another-member' };
    await expect(
      service.rescheduleBookingLegs(other, order.id, { deliveryDate: day(8) }),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      service.rescheduleBooking(other, order.id, day(8)),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      service.updateBookingContacts(other, order.id, {
        pickupContactName: 'New Sender',
      }),
    ).rejects.toMatchObject({ status: 404 });
  });

  it('rejects empty and unchanged edits and new-form delivery before an unlocked pickup', async () => {
    const { member, order } = await editableFixture();
    for (const dto of [
      {},
      { pickupDate: order.preferredPickupDate },
      { deliveryDate: day(1) },
      { newDate: day(8), pickupDate: day(3) },
    ]) {
      await expect(
        service.rescheduleBookingLegs(member, order.id, dto),
      ).rejects.toBeInstanceOf(BadRequestException);
    }
    await expect(
      service.updateBookingContacts(member, order.id, {}),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.updateBookingContacts(member, order.id, {
        deliveryContactName: order.recipientName,
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('notifies the owner after an admin contact edit', async () => {
    const { order } = await editableFixture();
    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;
    const notify = jest.spyOn(notifications, 'notify');
    await service.updateBookingContacts(admin, order.id, {
      deliveryContactName: 'New Recipient',
    });
    expect(notify).toHaveBeenCalledWith(
      order.senderId,
      'Booking contacts updated',
      expect.any(String),
      { orderId: order.id },
      false,
      'booking',
    );
  });
  it('applies the cutoff and simulation exemption to explicit pickup edits', async () => {
    const { member, order } = await editableFixture();
    store.setSystemConfig('daily_cutoff_time', '00:00');
    await expect(
      service.rescheduleBookingLegs(member, order.id, { pickupDate: day(1) }),
    ).rejects.toThrow(/cutoff/);
    const result = await runWithRequestContext(
      { testRunId: 'booking-edit-simulation' },
      () =>
        service.rescheduleBookingLegs(member, order.id, { pickupDate: day(0) }),
    );
    expect(result.preferredPickupDate).toBe(day(0));
  });

  it('rescues a stale unlocked pickup in the new form without pulling it back for delivery', async () => {
    const { member, order, pickup } = await editableFixture();
    store.saveOrder({
      ...store.getOrder(order.id)!,
      preferredPickupDate: day(-2),
    });
    store.saveStop({ ...pickup, scheduledDate: day(-2) });
    const result = await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });
    expect(result.preferredPickupDate).toBe(day(0));
    expect(result.pickupStop!.scheduledDate).toBe(day(0));
  });

  it('enforces the same confirmed leg locks for admins', async () => {
    const { order, pickup } = await editableFixture();
    attach(pickup, true);
    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;
    await expect(
      service.rescheduleBookingLegs(admin, order.id, { pickupDate: day(3) }),
    ).rejects.toThrow('Pickup');
    await expect(
      service.updateBookingContacts(admin, order.id, {
        pickupContactName: 'New Sender',
      }),
    ).rejects.toThrow('Pickup');
  });

  it('reserves capacity and writes inside the transaction, then notifies after commit', async () => {
    const { member, order } = await editableFixture();
    const admin = store
      .listProfiles()
      .find((profile) => profile.role === 'admin')!;
    let inside = false;
    jest.spyOn(unitOfWork, 'run').mockImplementation(async (fn) => {
      inside = true;
      try {
        return await fn();
      } finally {
        inside = false;
      }
    });
    const lock = jest.spyOn(unitOfWork, 'lock').mockImplementation(() => {
      expect(inside).toBe(true);
      return Promise.resolve();
    });
    const originalStopUpdate = stopRepository.update.bind(stopRepository);
    const originalOrderUpdate = orderRepository.update.bind(orderRepository);
    jest.spyOn(stopRepository, 'update').mockImplementation((id, patch) => {
      expect(inside).toBe(true);
      return originalStopUpdate(id, patch);
    });
    jest.spyOn(orderRepository, 'update').mockImplementation((id, patch) => {
      expect(inside).toBe(true);
      return originalOrderUpdate(id, patch);
    });
    const notify = jest
      .spyOn(notifications, 'notify')
      .mockImplementation(() => {
        expect(inside).toBe(false);
      });
    await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: day(8),
    });
    expect(lock).toHaveBeenCalledWith(`booking-capacity:${day(8)}`);
    expect(notify).toHaveBeenCalledTimes(1);
    await service.updateBookingContacts(admin, order.id, {
      deliveryContactName: 'New Recipient',
    });
    expect(notify).toHaveBeenCalledTimes(2);
  });
});
