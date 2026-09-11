import { AppStore } from '../store/app.store';
import { Order, OrderStatus } from '../store/types';
import {
  CAPACITY_CONSUMING_ORDER_STATUSES,
  STATUS_TRANSITIONS,
} from '../common/constants/status-transitions';
import { InMemoryOrderRepository } from './order.repository.memory';

describe('InMemoryOrderRepository.countForDeliveryDate', () => {
  const DATE = '2026-09-15';
  let store: AppStore;
  let repository: InMemoryOrderRepository;

  beforeEach(() => {
    store = new AppStore();
    repository = new InMemoryOrderRepository(store);
  });

  const seedOrder = (status: OrderStatus, date = DATE): Order =>
    store.createOrder({
      referenceCode: `RE-${status}-${date}`,
      senderId: 'sender-1',
      recipientName: 'Receiver',
      recipientContact: '09170000099',
      pickupAddress: 'Pickup',
      pickupLatitude: 14.1,
      pickupLongitude: 121.1,
      dropoffAddress: 'Dropoff',
      dropoffLatitude: 14.5,
      dropoffLongitude: 121.0,
      preferredPickupDate: date,
      preferredDeliveryDate: date,
      itemDescription: 'Documents',
      assignedHub: 'bulacan',
      currentStatus: status,
      failedAttemptCount: 0,
    });

  it('counts an order in every capacity-consuming status', async () => {
    for (const status of CAPACITY_CONSUMING_ORDER_STATUSES) {
      seedOrder(status);
    }

    await expect(repository.countForDeliveryDate(DATE)).resolves.toBe(
      CAPACITY_CONSUMING_ORDER_STATUSES.length,
    );
  });

  it('leaves cancelled orders out of the count', async () => {
    seedOrder('confirmed');
    seedOrder('confirmed');
    seedOrder('cancelled');

    await expect(repository.countForDeliveryDate(DATE)).resolves.toBe(2);
  });

  it('keeps the slot held by a failed or returned parcel (the day was spent)', async () => {
    seedOrder('failed_attempt');
    seedOrder('returned_to_sender');

    await expect(repository.countForDeliveryDate(DATE)).resolves.toBe(2);
  });

  it('gives the slot back when a counted order is cancelled', async () => {
    const order = seedOrder('confirmed');
    await expect(repository.countForDeliveryDate(DATE)).resolves.toBe(1);

    await repository.update(order.id, { currentStatus: 'cancelled' });

    await expect(repository.countForDeliveryDate(DATE)).resolves.toBe(0);
  });

  it('ignores orders on other delivery dates', async () => {
    seedOrder('confirmed');
    seedOrder('confirmed', '2026-09-16');

    await expect(repository.countForDeliveryDate(DATE)).resolves.toBe(1);
  });

  // Guards the constant itself: a status added to the state machine has to be
  // classified deliberately. Left out, it silently stops holding a slot and
  // the capacity gate quietly loosens.
  it('classifies every status the state machine knows about', () => {
    const known = Object.keys(STATUS_TRANSITIONS) as OrderStatus[];
    const unclassified = known.filter(
      (status) =>
        !CAPACITY_CONSUMING_ORDER_STATUSES.includes(status) &&
        status !== 'cancelled',
    );

    expect(unclassified).toEqual([]);
  });
});
