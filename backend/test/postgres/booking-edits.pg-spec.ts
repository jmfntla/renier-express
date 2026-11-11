import { Test, TestingModule } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';
import { BookingService } from '../../src/modules/booking/booking.service';
import { ClockService } from '../../src/common/clock/clock.service';
import { AppStore } from '../../src/store/app.store';
import { PgService } from '../../src/postgres/pg.service';
import { UnitOfWork } from '../../src/repositories/unit-of-work';
import { PostgresUnitOfWork } from '../../src/repositories/unit-of-work.postgres';
import { NotificationService } from '../../src/modules/notification/notification.service';
import { AiService } from '../../src/modules/ai/ai.service';
import { SettingsService } from '../../src/modules/settings/settings.service';
import { UploadService } from '../../src/modules/upload/upload.service';
import { Profile, Order, Stop } from '../../src/store/types';
import {
  closePg,
  createPgService,
  memberInput,
  orderInput,
  truncateAll,
} from './harness';
import { AiTrainingDataRepository } from '../../src/repositories/ai-training-data.repository';
import { PostgresAiTrainingDataRepository } from '../../src/repositories/ai-training-data.repository.postgres';
import { BatchRepository } from '../../src/repositories/batch.repository';
import { PostgresBatchRepository } from '../../src/repositories/batch.repository.postgres';
import { OrderStatusHistoryRepository } from '../../src/repositories/order-status-history.repository';
import { PostgresOrderStatusHistoryRepository } from '../../src/repositories/order-status-history.repository.postgres';
import { OrderRepository } from '../../src/repositories/order.repository';
import { PostgresOrderRepository } from '../../src/repositories/order.repository.postgres';
import { ProfileRepository } from '../../src/repositories/profile.repository';
import { PostgresProfileRepository } from '../../src/repositories/profile.repository.postgres';
import { ProofOfDeliveryRepository } from '../../src/repositories/proof-of-delivery.repository';
import { PostgresProofOfDeliveryRepository } from '../../src/repositories/proof-of-delivery.repository.postgres';
import { ProofOfPickupRepository } from '../../src/repositories/proof-of-pickup.repository';
import { PostgresProofOfPickupRepository } from '../../src/repositories/proof-of-pickup.repository.postgres';
import { RatingRepository } from '../../src/repositories/rating.repository';
import { PostgresRatingRepository } from '../../src/repositories/rating.repository.postgres';
import { RiderProfileRepository } from '../../src/repositories/rider-profile.repository';
import { PostgresRiderProfileRepository } from '../../src/repositories/rider-profile.repository.postgres';
import { StopRepository } from '../../src/repositories/stop.repository';
import { PostgresStopRepository } from '../../src/repositories/stop.repository.postgres';
import { ReferenceCodeRepository } from '../../src/repositories/reference-code.repository';
import { PostgresReferenceCodeRepository } from '../../src/repositories/reference-code.repository.postgres';
import { RiderLocationRepository } from '../../src/repositories/rider-location.repository';
import { PostgresRiderLocationRepository } from '../../src/repositories/rider-location.repository.postgres';
import { EncryptedArchiveRepository } from '../../src/repositories/encrypted-archive.repository';
import { PostgresEncryptedArchiveRepository } from '../../src/repositories/encrypted-archive.repository.postgres';

describe('Postgres booking edits', () => {
  let pg: PgService;
  let moduleRef: TestingModule;
  let service: BookingService;
  let member: Profile;
  let order: Order;
  let pickup: Stop;
  let delivery: Stop;
  let stops: StopRepository;
  let orders: OrderRepository;
  let batches: BatchRepository;
  let history: OrderStatusHistoryRepository;
  const notify = jest.fn();

  beforeAll(async () => {
    pg = createPgService();
    moduleRef = await Test.createTestingModule({
      providers: [
        BookingService,
        AppStore,
        { provide: ConfigService, useValue: new ConfigService() },
        {
          provide: ClockService,
          useValue: { now: () => new Date('2026-09-01T00:00:00Z') },
        },
        { provide: UnitOfWork, useValue: new PostgresUnitOfWork(pg) },
        { provide: NotificationService, useValue: { notify } },
        {
          provide: AiService,
          useValue: {
            getEffectiveDailyCapacity: () => Promise.resolve({ limit: 100 }),
          },
        },
        {
          provide: SettingsService,
          useValue: { getCutoffTime: () => '20:00' },
        },
        {
          provide: UploadService,
          useValue: { createSignedUrl: () => Promise.resolve(undefined) },
        },
        {
          provide: AiTrainingDataRepository,
          useValue: new PostgresAiTrainingDataRepository(pg),
        },
        { provide: BatchRepository, useValue: new PostgresBatchRepository(pg) },
        {
          provide: OrderStatusHistoryRepository,
          useValue: new PostgresOrderStatusHistoryRepository(pg),
        },
        { provide: OrderRepository, useValue: new PostgresOrderRepository(pg) },
        {
          provide: ProfileRepository,
          useValue: new PostgresProfileRepository(pg),
        },
        {
          provide: ProofOfDeliveryRepository,
          useValue: new PostgresProofOfDeliveryRepository(pg),
        },
        {
          provide: ProofOfPickupRepository,
          useValue: new PostgresProofOfPickupRepository(pg),
        },
        {
          provide: RatingRepository,
          useValue: new PostgresRatingRepository(pg),
        },
        {
          provide: RiderProfileRepository,
          useValue: new PostgresRiderProfileRepository(pg),
        },
        { provide: StopRepository, useValue: new PostgresStopRepository(pg) },
        {
          provide: ReferenceCodeRepository,
          useValue: new PostgresReferenceCodeRepository(pg),
        },
        {
          provide: RiderLocationRepository,
          useValue: new PostgresRiderLocationRepository(pg),
        },
        {
          provide: EncryptedArchiveRepository,
          useValue: new PostgresEncryptedArchiveRepository(pg),
        },
      ],
    }).compile();
    service = moduleRef.get(BookingService);
    stops = moduleRef.get(StopRepository);
    orders = moduleRef.get(OrderRepository);
    batches = moduleRef.get(BatchRepository);
    history = moduleRef.get(OrderStatusHistoryRepository);
  });
  beforeEach(async () => {
    await truncateAll(pg);
    notify.mockClear();
    member = await moduleRef.get(ProfileRepository).create(memberInput());
    order = await orders.create(
      orderInput(member.id, { currentStatus: 'assigned' }),
    );
    const base = {
      orderId: order.id,
      address: 'Integration address',
      latitude: 14.6,
      longitude: 121,
      contactName: member.fullName,
      contactNumber: member.contactNumber,
      assignedHub: order.assignedHub,
      isCompleted: false,
      isPriority: false,
    };
    pickup = await stops.create({
      ...base,
      type: 'pickup',
      scheduledDate: order.preferredPickupDate,
    });
    delivery = await stops.create({
      ...base,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
    });
  });
  afterAll(async () => {
    await moduleRef?.close();
    await closePg(pg);
  });
  const confirmPickup = async () => {
    const batch = await batches.create({
      batchDate: pickup.scheduledDate,
      assignedHub: order.assignedHub,
      clusterLabel: 0,
      isManuallyCreated: false,
      isConfirmed: true,
      isRouteOptimized: true,
      stopCount: 1,
    });
    await stops.update(pickup.id, { batchId: batch.id, routeSequenceIndex: 7 });
    return batch;
  };

  it('persists delivery-only reschedule while preserving confirmed pickup and rider status', async () => {
    const batch = await confirmPickup();
    await expect(
      service.rescheduleBookingLegs(member, order.id, {
        pickupDate: '2026-09-06',
      }),
    ).rejects.toMatchObject({ status: 400 });
    await service.rescheduleBookingLegs(member, order.id, {
      deliveryDate: '2026-09-10',
    });
    expect(await orders.getById(order.id)).toMatchObject({
      currentStatus: 'assigned',
      preferredPickupDate: '2026-09-07',
      preferredDeliveryDate: '2026-09-10',
    });
    expect(await stops.getById(pickup.id)).toMatchObject({
      batchId: batch.id,
      routeSequenceIndex: 7,
      scheduledDate: '2026-09-07',
    });
    expect(await stops.getById(delivery.id)).toMatchObject({
      scheduledDate: '2026-09-10',
    });
    expect(await batches.getById(batch.id)).toEqual(batch);
    expect(await history.listForOrder(order.id)).toHaveLength(0);
  });

  it('persists contact copies and rejects a mixed locked edit without writes', async () => {
    await service.updateBookingContacts(member, order.id, {
      pickupContactName: 'New Sender',
      pickupContactNumber: '09171112222',
    });
    expect(await stops.getById(pickup.id)).toMatchObject({
      contactName: 'New Sender',
      contactNumber: '09171112222',
    });
    expect(await orders.getById(order.id)).toEqual(order);
    await service.updateBookingContacts(member, order.id, {
      deliveryContactName: 'New Recipient',
      deliveryContactNumber: '09173334444',
    });
    expect(await stops.getById(delivery.id)).toMatchObject({
      contactName: 'New Recipient',
      contactNumber: '09173334444',
    });
    expect(await orders.getById(order.id)).toMatchObject({
      recipientName: 'New Recipient',
      recipientContact: '09173334444',
    });
    expect(await moduleRef.get(ProfileRepository).getById(member.id)).toEqual(
      member,
    );
    await confirmPickup();
    const beforeStops = await stops.listForOrder(order.id);
    const beforeOrder = await orders.getById(order.id);
    await expect(
      service.updateBookingContacts(member, order.id, {
        pickupContactName: 'Blocked Sender',
        deliveryContactName: 'Blocked Recipient',
      }),
    ).rejects.toMatchObject({ status: 400 });
    expect(await stops.listForOrder(order.id)).toEqual(beforeStops);
    expect(await orders.getById(order.id)).toEqual(beforeOrder);
  });

  it('rolls back the delivery contact stop when the order write fails', async () => {
    const update = jest
      .spyOn(orders, 'update')
      .mockRejectedValueOnce(new Error('write failed'));
    await expect(
      service.updateBookingContacts(member, order.id, {
        deliveryContactName: 'New Recipient',
      }),
    ).rejects.toThrow('write failed');
    update.mockRestore();
    expect(await stops.getById(delivery.id)).toEqual(delivery);
    expect(await orders.getById(order.id)).toEqual(order);
    expect(notify).not.toHaveBeenCalled();
  });

  it('serializes two reschedules competing for the last delivery slot', async () => {
    const second = await orders.create(orderInput(member.id));
    for (const stop of [pickup, delivery]) {
      await stops.create({ ...stop, orderId: second.id });
    }
    const ai = moduleRef.get(AiService);
    jest
      .spyOn(ai, 'getEffectiveDailyCapacity')
      .mockResolvedValue({ limit: 1 } as Awaited<
        ReturnType<AiService['getEffectiveDailyCapacity']>
      >);
    const results = await Promise.allSettled([
      service.rescheduleBookingLegs(member, order.id, {
        deliveryDate: '2026-09-10',
      }),
      service.rescheduleBookingLegs(member, second.id, {
        deliveryDate: '2026-09-10',
      }),
    ]);
    expect(
      results.filter((result) => result.status === 'fulfilled'),
    ).toHaveLength(1);
    expect(
      results.filter((result) => result.status === 'rejected'),
    ).toHaveLength(1);
    expect(await orders.countForDeliveryDate('2026-09-10')).toBe(1);
    jest.restoreAllMocks();
  });
});
