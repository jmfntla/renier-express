import { Order, Stop } from '../../store/types';
import { describeUnassignedStop } from './unassigned-stop';

describe('describeUnassignedStop', () => {
  it('carries the booking dates the app needs to spot a same-day delivery', () => {
    const stop = { id: 'stop-1', orderId: 'order-1', type: 'delivery' } as Stop;
    const order = {
      id: 'order-1',
      referenceCode: 'RE-20261113-0004',
      recipientName: 'Liza Mendoza',
      pickupAddress: 'San Antonio, Binan',
      dropoffAddress: 'Salawag, Dasmarinas',
      itemDescription: 'Parcel',
      preferredPickupDate: '2026-11-13',
      preferredDeliveryDate: '2026-11-13',
    } as Order;

    expect(describeUnassignedStop(stop, order, 'batch-a')).toMatchObject({
      id: 'stop-1',
      referenceCode: 'RE-20261113-0004',
      preferredPickupDate: '2026-11-13',
      preferredDeliveryDate: '2026-11-13',
      pickupBatchId: 'batch-a',
    });
  });

  it('still describes a stop whose order is missing', () => {
    const stop = { id: 'stop-2', orderId: 'gone', type: 'pickup' } as Stop;
    expect(describeUnassignedStop(stop, undefined)).toMatchObject({
      id: 'stop-2',
      preferredPickupDate: undefined,
    });
  });
});
