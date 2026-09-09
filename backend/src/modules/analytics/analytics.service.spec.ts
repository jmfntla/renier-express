import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import { runWithRequestContext } from '../../common/request-context';
import { philippineDateKey } from '../../common/utils/philippine-time';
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
import { AnalyticsService } from './analytics.service';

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

  const seedPendingBooking = (referenceCode: string, testRunId?: string) => {
    const today = philippineDateKey();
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
      preferredPickupDate: today,
      preferredDeliveryDate: today,
      itemDescription: 'Scoped item',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      failedAttemptCount: 0,
      testRunId,
    });

    store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: today,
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
});
