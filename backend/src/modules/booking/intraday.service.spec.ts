import { BadRequestException, ConflictException } from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { Test } from '@nestjs/testing';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryNotificationRepositoryProvider,
  logMailServiceProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryReferenceCodeRepositoryProvider,
  inMemoryRiderLocationRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import {
  addDaysToDateKey,
  philippineDateKey,
  philippineMinutesOfDay,
} from '../../common/utils/philippine-time';
import { SettingsService } from '../settings/settings.service';
import { IntradayService } from './intraday.service';
import {
  ITEM_DIMENSION_MAX_CM,
  ITEM_WEIGHT_MAX_KG,
} from './dto/item-handling.dto';

describe('IntradayService', () => {
  let store: AppStore;
  let service: IntradayService;

  /**
   * The cutoff is a wall-clock rule, so a literal like "20:00" would make the
   * suite pass or fail depending on the hour it runs. Anchor it to the current
   * PH time instead: +1 minute is always still open, 0 is always past.
   */
  function setCutoffRelativeToNow(offsetMinutes: number) {
    const minutes = philippineMinutesOfDay(new Date()) + offsetMinutes;
    const value = `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(
      minutes % 60,
    ).padStart(2, '0')}`;
    store.setSystemConfig('daily_cutoff_time', value);
    return value;
  }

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
        inMemoryReferenceCodeRepositoryProvider,
        inMemoryRiderLocationRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        NotificationService,
        logMailServiceProvider,
        { provide: RouteService, useValue: { optimize: jest.fn() } },
        SettingsService,
        IntradayService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(IntradayService);
    setCutoffRelativeToNow(1);
  });

  function createPendingInsertion(expiresAt: string) {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const today = philippineDateKey();
    return store.createOrder({
      referenceCode: 'RE-20260704-0001',
      senderId: member.id,
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'A',
      pickupLatitude: 14.5,
      pickupLongitude: 121.0,
      dropoffAddress: 'B',
      dropoffLatitude: 14.6,
      dropoffLongitude: 121.1,
      preferredPickupDate: today,
      preferredDeliveryDate: today,
      itemDescription: 'Box',
      assignedHub: 'makati',
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
      intradayExpiresAt: expiresAt,
    });
  }

  function createEligibleRider(
    options: {
      latitude?: number;
      longitude?: number;
      recordedAt?: string;
    } = {},
  ) {
    const rider = store.listRiderProfiles()[0];
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.id === rider.profileId)!;
    const batch = store.createBatch({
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
      latitude: options.latitude ?? 14.55,
      longitude: options.longitude ?? 121.045,
      recordedAt: options.recordedAt ?? new Date().toISOString(),
    });
    return { riderUser, batch };
  }

  function memberDto(overrides: Record<string, unknown> = {}) {
    return {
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
      ...overrides,
    } as Parameters<IntradayService['createIntraday']>[1];
  }

  function member() {
    return store.listProfiles().find((profile) => profile.role === 'member')!;
  }

  it('uses the default delivery fee when the setting is unchanged', async () => {
    createEligibleRider();

    const result = await service.createIntraday(member(), memberDto());

    const order = store.getOrder(result.order.id)!;
    expect(order.deliveryFeeAmount).toBe(100);
    expect(order.totalCollectionAmount).toBe(100);
  });

  it('uses the configured delivery fee without payment on delivery', async () => {
    createEligibleRider();
    store.setSystemConfig('delivery_fee_php', 150);

    const result = await service.createIntraday(member(), memberDto());

    const order = store.getOrder(result.order.id)!;
    expect(order.paymentOnDelivery).toBe(false);
    expect(order.codAmount).toBeUndefined();
    expect(order.deliveryFeeAmount).toBe(150);
    expect(order.totalCollectionAmount).toBe(150);
  });

  it('adds the configured delivery fee to the rounded COD amount', async () => {
    createEligibleRider();
    store.setSystemConfig('delivery_fee_php', 150);

    const result = await service.createIntraday(
      member(),
      memberDto({ paymentOnDelivery: true, codAmount: 250.126 }),
    );

    const order = store.getOrder(result.order.id)!;
    expect(order.paymentOnDelivery).toBe(true);
    expect(order.codAmount).toBe(250.13);
    expect(order.deliveryFeeAmount).toBe(150);
    expect(order.totalCollectionAmount).toBe(400.13);
  });

  it('keeps a future delivery separate from an accepted same-day pickup', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const { riderUser, batch } = createEligibleRider();
    const deliveryDate = addDaysToDateKey(philippineDateKey(), 2);

    const result = await service.createIntraday(member, {
      ...memberDto(),
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.045,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.05,
      preferredDeliveryDate: `${deliveryDate}T00:00:00.000Z`,
      itemDescription: 'Box',
    });

    expect(result.order.preferredPickupDate).toBe(philippineDateKey());
    expect(result.order.preferredDeliveryDate).toBe(deliveryDate);

    await service.acceptInsertion(batch.id, result.order.id, riderUser);

    const stops = store
      .listStops()
      .filter((stop) => stop.orderId === result.order.id);
    const pickup = stops.find((stop) => stop.type === 'pickup')!;
    const delivery = stops.find((stop) => stop.type === 'delivery')!;
    expect(pickup.scheduledDate).toBe(philippineDateKey());
    expect(pickup.batchId).toBe(batch.id);
    expect(delivery.scheduledDate).toBe(deliveryDate);
    expect(delivery.batchId).toBeUndefined();
    expect(store.getBatch(batch.id)!.stopCount).toBe(1);
  });

  it('refuses a same-day request whose pickup and delivery are one place', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    createEligibleRider();

    await expect(
      service.createIntraday(member, {
        ...memberDto(),
        recipientName: 'Ana',
        recipientContact: '09170000009',
        pickupAddress: 'Makati pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.045,
        dropoffAddress: 'makati  pickup',
        dropoffLatitude: 14.56,
        dropoffLongitude: 121.05,
        itemDescription: 'Box',
      }),
    ).rejects.toThrow(/must be different/);
  });

  it('carries declared handling onto the same-day order', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    createEligibleRider();

    const result = await service.createIntraday(member, {
      ...memberDto(),
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.045,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.05,
      itemDescription: 'Box',
      itemWeightKg: 1.5,
      itemLengthCm: 30,
      itemWidthCm: 20,
      itemHeightCm: 15,
      isFragile: true,
    });

    expect(result.order.isFragile).toBe(true);
    expect(result.order.itemLengthCm).toBe(30);
    expect(result.order.keepUpright).toBe(false);
  });

  it('gives each accepted stop its own contact', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const { riderUser, batch } = createEligibleRider();

    const result = await service.createIntraday(member, {
      ...memberDto(),
      recipientName: 'Ana',
      recipientContact: '09170000009',
      pickupAddress: 'Makati pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.045,
      dropoffAddress: 'Makati delivery',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.05,
      preferredDeliveryDate: `${philippineDateKey()}T00:00:00.000Z`,
      itemDescription: 'Box',
    });

    await service.acceptInsertion(batch.id, result.order.id, riderUser);

    const stops = store
      .listStops()
      .filter((stop) => stop.orderId === result.order.id);
    const pickup = stops.find((stop) => stop.type === 'pickup')!;
    const delivery = stops.find((stop) => stop.type === 'delivery')!;

    // The rider meets the sender at the pickup and the recipient at the
    // delivery. Writing the recipient onto both is what left the apps unable
    // to tell one leg from the other.
    expect(pickup.contactName).toBe(member.fullName);
    expect(pickup.contactNumber).toBe(member.contactNumber);
    expect(delivery.contactName).toBe('Ana');
    expect(delivery.contactNumber).toBe('09170000009');
    expect(pickup.contactName).not.toBe(delivery.contactName);
  });

  it('rejects an intraday delivery date in the past', async () => {
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;
    const yesterday = addDaysToDateKey(philippineDateKey(), -1);

    await expect(
      service.createIntraday(member, {
        ...memberDto(),
        recipientName: 'Ana',
        recipientContact: '09170000009',
        pickupAddress: 'Makati pickup',
        pickupLatitude: 14.55,
        pickupLongitude: 121.045,
        dropoffAddress: 'Makati delivery',
        dropoffLatitude: 14.56,
        dropoffLongitude: 121.05,
        preferredDeliveryDate: `${yesterday}T00:00:00.000Z`,
        itemDescription: 'Box',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('refuses a same-day request placed after the daily cutoff', async () => {
    const cutoffTime = setCutoffRelativeToNow(0);
    createEligibleRider();

    await expect(service.createIntraday(member(), memberDto())).rejects.toThrow(
      new RegExp(`daily ${cutoffTime} cutoff`),
    );
    await expect(
      service.createIntraday(member(), memberDto()),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('says nobody is on the road when no rider has a route today', async () => {
    // The memory store seeds one confirmed batch for today; with it gone no
    // rider is out at all, which is a different refusal to "out, but not near".
    for (const batch of store.listBatches()) {
      store.deleteBatch(batch.id);
    }

    await expect(service.createIntraday(member(), memberDto())).rejects.toThrow(
      /No rider is out on a route today/,
    );
  });

  it('says riders are out but too far when none is within the radius', async () => {
    // On a route today, fresh fix, but roughly 100 km north of the pickup.
    createEligibleRider({ latitude: 15.45, longitude: 121.045 });

    await expect(service.createIntraday(member(), memberDto())).rejects.toThrow(
      /none is close enough to your pickup address/,
    );
  });

  it('does not treat a stale location as a nearby rider', async () => {
    // Same coordinates that qualify in the happy path, but the fix is old
    // enough that it no longer proves where the rider is now.
    createEligibleRider({
      recordedAt: new Date(Date.now() - 60 * 60 * 1000).toISOString(),
    });

    await expect(service.createIntraday(member(), memberDto())).rejects.toThrow(
      /none is close enough to your pickup address/,
    );
  });

  const invalidMeasurements: [string, unknown, string][] = [];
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

  it.each(invalidMeasurements)(
    'rejects internal parcel %s=%p with the DTO message',
    async (field, value, message) => {
      createEligibleRider();
      const orderCount = store.listOrders().length;
      await expect(
        service.createIntraday(member(), memberDto({ [field]: value })),
      ).rejects.toThrow(new BadRequestException(message));
      expect(store.listOrders()).toHaveLength(orderCount);
    },
  );

  it('rejects a wholly undeclared same-day parcel', async () => {
    createEligibleRider();
    await expect(
      service.createIntraday(
        member(),
        memberDto({
          itemLengthCm: undefined,
          itemWidthCm: undefined,
          itemHeightCm: undefined,
          itemWeightKg: undefined,
        }),
      ),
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
  ])(
    'accepts the inclusive same-day parcel boundaries %p',
    async (handling) => {
      createEligibleRider();
      await expect(
        service.createIntraday(member(), memberDto(handling)),
      ).resolves.toMatchObject({ order: handling });
    },
  );

  it('auto-declines overdue insertions and queues them for the next day', async () => {
    const order = createPendingInsertion(
      new Date(Date.now() - 60_000).toISOString(),
    );

    const expiredCount = await service.expireOverdueInsertions();

    expect(expiredCount).toBe(1);
    const updated = store.getOrder(order.id)!;
    const tomorrow = addDaysToDateKey(philippineDateKey(), 1);
    expect(updated.currentStatus).toBe('confirmed');
    expect(updated.preferredPickupDate).toBe(tomorrow);
    expect(updated.preferredDeliveryDate).toBe(tomorrow);
    expect(updated.intradayExpiresAt).toBeUndefined();
    expect(store.listNotifications(order.senderId).at(-1)?.title).toBe(
      'Pickup rescheduled',
    );
  });

  it('leaves pending insertions untouched before the deadline', async () => {
    const order = createPendingInsertion(
      new Date(Date.now() + 5 * 60_000).toISOString(),
    );

    const expiredCount = await service.expireOverdueInsertions();

    expect(expiredCount).toBe(0);
    expect(store.getOrder(order.id)!.currentStatus).toBe('order_placed');
  });

  it('rejects a rider accept after the response deadline', async () => {
    const order = createPendingInsertion(
      new Date(Date.now() - 60_000).toISOString(),
    );
    const riderUser = store
      .listProfiles()
      .find((profile) => profile.role === 'rider')!;
    const riderProfile = store.getRiderByProfileId(riderUser.id)!;
    const batch = store.createBatch({
      batchDate: philippineDateKey(),
      assignedHub: 'makati',
      assignedRiderId: riderProfile.id,
      clusterLabel: 0,
      isManuallyCreated: true,
      isConfirmed: true,
      isRouteOptimized: false,
      stopCount: 0,
    });

    await expect(
      service.acceptInsertion(batch.id, order.id, riderUser),
    ).rejects.toThrow(ConflictException);

    const updated = store.getOrder(order.id)!;
    expect(updated.currentStatus).toBe('confirmed');
    expect(updated.preferredDeliveryDate).toBe(
      addDaysToDateKey(philippineDateKey(), 1),
    );
  });
  it.each(['declined', 'expired'] as const)(
    'sends %s insertion alerts only to active approved non-deleted admins',
    async (outcome) => {
      const oldAdmin = store.listProfiles().find((p) => p.role === 'admin')!;
      oldAdmin.deletedAt = '2030-01-01T00:00:00Z';
      const input = {
        role: 'admin' as const,
        fullName: 'Admin',
        contactNumber: '',
        password: 'secret',
        registrationStatus: 'approved' as const,
        isActive: true,
      };
      const active = store.createProfile({
        ...input,
        email: 'active@example.test',
      });
      const secondActive = store.createProfile({
        ...input,
        email: 'active2@example.test',
      });
      const inactive = store.createProfile({
        ...input,
        email: 'inactive@example.test',
        isActive: false,
      });
      const pending = store.createProfile({
        ...input,
        email: 'pending@example.test',
        registrationStatus: 'pending',
      });
      const order = createPendingInsertion(
        new Date(Date.now() - 60_000).toISOString(),
      );
      if (outcome === 'declined') {
        const rider = store.listProfiles().find((p) => p.role === 'rider')!;
        await service.declineInsertion(order.id, 'Unavailable', rider);
      } else {
        await service.expireOverdueInsertions();
      }
      for (const admin of [oldAdmin, active, secondActive, inactive, pending]) {
        const alerts = store
          .listNotifications(admin.id)
          .filter((n) => n.data?.orderId === order.id);
        expect(alerts).toHaveLength(
          admin.id === active.id || admin.id === secondActive.id ? 1 : 0,
        );
      }
    },
  );
});
