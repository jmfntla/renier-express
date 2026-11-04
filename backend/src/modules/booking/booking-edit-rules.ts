import { isPostPickupStatus } from '../../common/constants/status-transitions';
import { Batch, Order, Stop } from '../../store/types';

type LegEditability = {
  locked: boolean;
  reason: 'closed' | 'completed' | 'batched' | null;
};

export function getLegEditability(
  order: Pick<Order, 'currentStatus'>,
  pickupStop: Pick<Stop, 'isCompleted' | 'batchId'> | undefined,
  deliveryStop: Pick<Stop, 'isCompleted' | 'batchId'> | undefined,
  batches: ReadonlyArray<Pick<Batch, 'id' | 'isConfirmed'>>,
): { pickup: LegEditability; delivery: LegEditability } {
  const status = order.currentStatus;
  if (
    [
      'order_placed',
      'delivered',
      'cancelled',
      'returned_to_sender',
      'rescheduled',
    ].includes(status)
  ) {
    return {
      pickup: { locked: true, reason: 'closed' },
      delivery: { locked: true, reason: 'closed' },
    };
  }
  const confirmed = (batchId?: string) =>
    batches.some((batch) => batch.id === batchId && batch.isConfirmed);
  const pickup: LegEditability =
    pickupStop?.isCompleted ||
    status === 'out_for_pickup' ||
    isPostPickupStatus(status)
      ? { locked: true, reason: 'completed' }
      : confirmed(pickupStop?.batchId)
        ? { locked: true, reason: 'batched' }
        : { locked: false, reason: null };
  const delivery: LegEditability =
    deliveryStop?.isCompleted || status === 'out_for_delivery'
      ? { locked: true, reason: 'completed' }
      : status !== 'failed_attempt' && confirmed(deliveryStop?.batchId)
        ? { locked: true, reason: 'batched' }
        : { locked: false, reason: null };
  return { pickup, delivery };
}
