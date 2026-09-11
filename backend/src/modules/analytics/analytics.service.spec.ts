import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { runWithRequestContext } from '../../common/request-context';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import {
  inMemoryAiTrainingDataRepositoryProvider,
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryOrderStatusHistoryRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { AppStore } from '../../store/app.store';
import type { OrderStatus } from '../../store/types';
import { AnalyticsService, exportOrdersCsvFilename } from './analytics.service';

describe('AnalyticsService', () => {
  let store: AppStore;
  let service: AnalyticsService;

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        ClockService,
        AppStore,
        inMemoryAiTrainingDataRepositoryProvider,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryOrderStatusHistoryRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        AnalyticsService,
      ],
    }).compile();

    store = moduleRef.get(AppStore);
    service = moduleRef.get(AnalyticsService);
  });

  const seedOrder = (options: {
    referenceCode: string;
    testRunId?: string;
    deliveryDate?: string;
    status?: OrderStatus;
  }) => {
    const deliveryDate = options.deliveryDate ?? philippineDateKey();
    const { referenceCode, testRunId } = options;
    const member = store
      .listProfiles()
      .find((profile) => profile.role === 'member')!;

    const order = store.createOrder({
      referenceCode,
      senderId: member.id,
      recipientName: 'Analytics Test',
      recipientContact: '09170000300',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.55,
      pickupLongitude: 121.02,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.56,
      dropoffLongitude: 121.03,
      preferredPickupDate: deliveryDate,
      preferredDeliveryDate: deliveryDate,
      itemDescription: 'Scoped item',
      assignedHub: 'makati',
      currentStatus: options.status ?? 'confirmed',
      failedAttemptCount: 0,
      testRunId,
    });

    store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: deliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub: 'makati',
      isCompleted: false,
      isPriority: false,
      testRunId,
    });

    return order;
  };

  const seedPendingBooking = (referenceCode: string, testRunId?: string) =>
    seedOrder({ referenceCode, testRunId });

  const dataRowsOf = (csv: string) =>
    csv
      .trim()
      .split('\n')
      .slice(1)
      .filter((line) => line.trim().length > 0);

  it('counts only untagged rows for an ordinary request', async () => {
    // The seeded demo rows are untagged, so compare against the baseline.
    const before = await service.dashboard();

    seedPendingBooking('RE-20260605-5001');
    seedPendingBooking('RE-20260605-5002', 'sim-1');
    seedPendingBooking('RE-20260605-5003', 'sim-1');

    const after = await service.dashboard();

    // The dashboard has to agree with batching, which ignores tagged stops.
    expect(after.pendingBookings).toBe(before.pendingBookings + 1);
    expect(after.totalOrders).toBe(before.totalOrders + 1);
  });

  it('counts only its own rows for a test-run request', async () => {
    seedPendingBooking('RE-20260605-5004');
    seedPendingBooking('RE-20260605-5005', 'sim-1');
    seedPendingBooking('RE-20260605-5006', 'sim-2');

    const dashboard = await runWithRequestContext({ testRunId: 'sim-1' }, () =>
      service.dashboard(),
    );

    expect(dashboard.pendingBookings).toBe(1);
    expect(dashboard.totalOrders).toBe(1);
  });

  it('exports only the rows the caller can see', async () => {
    seedPendingBooking('RE-20260605-5007');
    seedPendingBooking('RE-20260605-5008', 'sim-1');

    const csv = await service.exportOrdersCsv();

    expect(csv).toContain('RE-20260605-5007');
    expect(csv).not.toContain('RE-20260605-5008');
  });

  it('exports future-dated bookings when no range is given', async () => {
    // The whole point of the export is tomorrow's manifest. The default used
    // to be the 30 days ending today, so a service people book ahead exported
    // an empty file and said nothing about it (F42).
    const today = philippineDateKey();
    seedOrder({
      referenceCode: 'RE-20260605-5009',
      deliveryDate: addDaysToDateKey(today, 1),
    });
    seedOrder({
      referenceCode: 'RE-20260605-5010',
      deliveryDate: addDaysToDateKey(today, 45),
    });
    seedOrder({
      referenceCode: 'RE-20260605-5011',
      deliveryDate: addDaysToDateKey(today, -120),
    });

    const csv = await service.exportOrdersCsv();

    expect(csv).toContain('RE-20260605-5009');
    expect(csv).toContain('RE-20260605-5010');
    // Far-past rows come along too: with no bounds, "all" means all.
    expect(csv).toContain('RE-20260605-5011');
  });

  it('still bounds the export when a range is given', async () => {
    const today = philippineDateKey();
    const tomorrow = addDaysToDateKey(today, 1);
    seedOrder({ referenceCode: 'RE-20260605-5012', deliveryDate: today });
    seedOrder({ referenceCode: 'RE-20260605-5013', deliveryDate: tomorrow });

    const csv = await service.exportOrdersCsv(tomorrow, tomorrow);

    expect(csv).toContain('RE-20260605-5013');
    expect(csv).not.toContain('RE-20260605-5012');
  });

  it('leaves the far end open when only one bound is given', async () => {
    const today = philippineDateKey();
    seedOrder({
      referenceCode: 'RE-20260605-5014',
      deliveryDate: addDaysToDateKey(today, -3),
    });
    seedOrder({
      referenceCode: 'RE-20260605-5015',
      deliveryDate: addDaysToDateKey(today, 90),
    });

    const forward = await service.exportOrdersCsv(today, undefined);
    expect(forward).toContain('RE-20260605-5015');
    expect(forward).not.toContain('RE-20260605-5014');

    const backward = await service.exportOrdersCsv(undefined, today);
    expect(backward).toContain('RE-20260605-5014');
    expect(backward).not.toContain('RE-20260605-5015');
  });

  it('keeps cancelled orders unless the caller filters them out', async () => {
    const tomorrow = addDaysToDateKey(philippineDateKey(), 1);
    seedOrder({
      referenceCode: 'RE-20260605-5016',
      deliveryDate: tomorrow,
      status: 'confirmed',
    });
    seedOrder({
      referenceCode: 'RE-20260605-5017',
      deliveryDate: tomorrow,
      status: 'cancelled',
    });

    // An unfiltered export has to agree with the admin order list, which shows
    // cancelled orders.
    const everything = await service.exportOrdersCsv();
    expect(everything).toContain('RE-20260605-5017');

    // A manifest asks for the statuses it intends to drive to.
    const manifest = await service.exportOrdersCsv(
      tomorrow,
      tomorrow,
      'confirmed,batched,assigned',
    );
    expect(manifest).toContain('RE-20260605-5016');
    expect(manifest).not.toContain('RE-20260605-5017');
    // Nothing cancelled survives the filter, seeded demo rows included.
    expect(
      dataRowsOf(manifest).filter((row) => row.includes(',cancelled,')),
    ).toHaveLength(0);
  });

  it('treats an empty bound as no bound', async () => {
    // Express hands `?to=` through as '', which sorts below every date key.
    const today = philippineDateKey();
    seedOrder({
      referenceCode: 'RE-20260605-5018',
      deliveryDate: addDaysToDateKey(today, 7),
    });

    expect(await service.exportOrdersCsv('', '')).toContain(
      'RE-20260605-5018',
    );
    expect(exportOrdersCsvFilename('', '')).toBe('orders-all.csv');
  });

  it('rejects a status filter it does not recognise', async () => {
    await expect(
      service.exportOrdersCsv(undefined, undefined, 'confirmed,canceled'),
    ).rejects.toThrow(/canceled/);
  });
});

describe('exportOrdersCsvFilename', () => {
  // The old name was `orders-all-to-today.csv` whatever the export held, which
  // is how a 2-row file could pass for the whole table.
  it('names an unbounded export after everything it holds', () => {
    expect(exportOrdersCsvFilename()).toBe('orders-all.csv');
  });

  it('states both bounds when both are given', () => {
    expect(exportOrdersCsvFilename('2026-09-01', '2026-09-30')).toBe(
      'orders-2026-09-01-to-2026-09-30.csv',
    );
  });

  it('says which end is open when only one bound is given', () => {
    expect(exportOrdersCsvFilename('2026-09-01')).toBe(
      'orders-from-2026-09-01.csv',
    );
    expect(exportOrdersCsvFilename(undefined, '2026-09-30')).toBe(
      'orders-through-2026-09-30.csv',
    );
  });

  it('records a status filter in the name', () => {
    expect(
      exportOrdersCsvFilename('2026-09-13', '2026-09-13', 'confirmed,batched'),
    ).toBe('orders-2026-09-13-to-2026-09-13-status-confirmed+batched.csv');
  });
});
