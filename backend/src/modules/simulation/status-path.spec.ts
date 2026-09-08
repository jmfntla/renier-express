import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import { OrderStatus } from '../../store/types';
import { isForwardMove, statusPath } from './status-path';

describe('statusPath', () => {
  it('returns an empty path when already at the target', () => {
    expect(statusPath('delivered', 'delivered')).toEqual([]);
  });

  it('walks order_placed all the way to delivered', () => {
    const path = statusPath('order_placed', 'delivered');
    expect(path).toBeDefined();
    expect(path?.[path.length - 1]).toBe('delivered');
  });

  it('only emits legal transitions', () => {
    const path = statusPath('order_placed', 'delivered') as OrderStatus[];
    let current: OrderStatus = 'order_placed';
    for (const next of path) {
      expect(STATUS_TRANSITIONS[current]).toContain(next);
      current = next;
    }
  });

  it('reports terminal statuses as unreachable rather than inventing a path', () => {
    expect(statusPath('delivered', 'cancelled')).toBeUndefined();
    expect(statusPath('cancelled', 'confirmed')).toBeUndefined();
  });

  it('finds the reschedule loop back to a delivery', () => {
    const path = statusPath('failed_attempt', 'delivered');
    expect(path).toContain('rescheduled');
  });
});

describe('isForwardMove', () => {
  it('allows moves along the lifecycle', () => {
    expect(isForwardMove('order_placed', 'delivered')).toBe(true);
    expect(isForwardMove('assigned', 'picked_up')).toBe(true);
  });

  it('refuses to rewind an order that is already further along', () => {
    // statusPath can find in_transit -> arrived_at_hub -> batched -> assigned
    // -> out_for_pickup -> picked_up, which would un-deliver a seeded order.
    expect(isForwardMove('in_transit', 'picked_up')).toBe(false);
    expect(isForwardMove('delivered', 'out_for_delivery')).toBe(false);
  });

  it('treats staying put as not a forward move', () => {
    expect(isForwardMove('picked_up', 'picked_up')).toBe(false);
  });

  it('allows the off-path outcomes from anywhere', () => {
    expect(isForwardMove('out_for_delivery', 'failed_attempt')).toBe(true);
    expect(isForwardMove('confirmed', 'cancelled')).toBe(true);
    expect(isForwardMove('failed_attempt', 'rescheduled')).toBe(true);
  });
});
