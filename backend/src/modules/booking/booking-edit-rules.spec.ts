import { getLegEditability } from './booking-edit-rules';
import { OrderStatus } from '../../store/types';

describe('getLegEditability', () => {
  const batch = { id: 'batch', isConfirmed: true };
  const open = { isCompleted: false, batchId: batch.id };
  it.each([
    'order_placed',
    'delivered',
    'cancelled',
    'returned_to_sender',
    'rescheduled',
  ] as OrderStatus[])(
    'closes both legs for %s before other reasons',
    (currentStatus) => {
      expect(
        getLegEditability(
          { currentStatus },
          { ...open, isCompleted: true },
          open,
          [batch],
        ),
      ).toEqual({
        pickup: { locked: true, reason: 'closed' },
        delivery: { locked: true, reason: 'closed' },
      });
    },
  );
  it.each([
    'out_for_pickup',
    'picked_up',
    'in_transit',
    'arrived_at_hub',
    'failed_attempt',
  ] as OrderStatus[])(
    'locks pickup as completed during %s but allows unbatched delivery',
    (currentStatus) => {
      expect(
        getLegEditability({ currentStatus }, open, undefined, [batch]),
      ).toEqual({
        pickup: { locked: true, reason: 'completed' },
        delivery: { locked: false, reason: null },
      });
    },
  );
  it('gives completed precedence over confirmed and locks delivery in progress', () => {
    expect(
      getLegEditability({ currentStatus: 'out_for_delivery' }, open, open, [
        batch,
      ]),
    ).toEqual({
      pickup: { locked: true, reason: 'completed' },
      delivery: { locked: true, reason: 'completed' },
    });
    expect(
      getLegEditability(
        { currentStatus: 'confirmed' },
        { ...open, isCompleted: true },
        { ...open, isCompleted: true },
        [batch],
      ),
    ).toEqual({
      pickup: { locked: true, reason: 'completed' },
      delivery: { locked: true, reason: 'completed' },
    });
  });
  it('locks both confirmed stops, but neither draft nor missing batches', () => {
    expect(
      getLegEditability({ currentStatus: 'assigned' }, open, open, [batch]),
    ).toEqual({
      pickup: { locked: true, reason: 'batched' },
      delivery: { locked: true, reason: 'batched' },
    });
    for (const batches of [[], [{ ...batch, isConfirmed: false }]]) {
      expect(
        getLegEditability({ currentStatus: 'assigned' }, open, open, batches),
      ).toEqual({
        pickup: { locked: false, reason: null },
        delivery: { locked: false, reason: null },
      });
    }
  });
  it('unlocks a failed attempt on a confirmed batch unless the delivery stop completed', () => {
    expect(
      getLegEditability({ currentStatus: 'failed_attempt' }, open, open, [
        batch,
      ]).delivery.locked,
    ).toBe(false);
    expect(
      getLegEditability(
        { currentStatus: 'failed_attempt' },
        open,
        { ...open, isCompleted: true },
        [batch],
      ).delivery.reason,
    ).toBe('completed');
  });
});
