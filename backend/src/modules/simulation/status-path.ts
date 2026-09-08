import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import { OrderStatus } from '../../store/types';

/**
 * Shortest legal route between two order statuses.
 *
 * The seeder needs to park orders at specific statuses, and hardcoding the
 * steps would mean the seeder and STATUS_TRANSITIONS could disagree — the
 * seeder would then quietly produce orders whose history is impossible. This
 * reads the same table the status service enforces, so they cannot drift.
 *
 * Returns the statuses to pass through, excluding `from` and including `to`,
 * or undefined when no legal path exists (e.g. delivered -> cancelled).
 */
export function statusPath(
  from: OrderStatus,
  to: OrderStatus,
): OrderStatus[] | undefined {
  if (from === to) {
    return [];
  }

  const queue: OrderStatus[][] = [[from]];
  const seen = new Set<OrderStatus>([from]);

  while (queue.length > 0) {
    const path = queue.shift() as OrderStatus[];
    const tail = path[path.length - 1];
    for (const next of STATUS_TRANSITIONS[tail]) {
      if (seen.has(next)) {
        continue;
      }
      const extended = [...path, next];
      if (next === to) {
        return extended.slice(1);
      }
      seen.add(next);
      queue.push(extended);
    }
  }

  return undefined;
}

/**
 * Position along the normal forward lifecycle.
 *
 * STATUS_TRANSITIONS contains real cycles — `arrived_at_hub` can return to
 * `batched`, and `failed_attempt` can return to `confirmed` via `rescheduled`
 * — because rescheduling genuinely sends an order round again. A shortest-path
 * search therefore happily walks an order *backwards* to reach an earlier
 * status, which for a seeder means rewinding a delivery that already happened.
 *
 * Statuses off the linear path (cancelled, failed_attempt, rescheduled,
 * returned_to_sender) have no rank: they are reachable from wherever the order
 * currently is and are never "behind" it.
 */
const FORWARD_RANK: Partial<Record<OrderStatus, number>> = {
  order_placed: 0,
  confirmed: 1,
  batched: 2,
  assigned: 3,
  out_for_pickup: 4,
  picked_up: 5,
  in_transit: 6,
  arrived_at_hub: 7,
  out_for_delivery: 8,
  delivered: 9,
};

/** False when `target` sits at or behind `from` on the forward lifecycle. */
export function isForwardMove(from: OrderStatus, to: OrderStatus): boolean {
  const fromRank = FORWARD_RANK[from];
  const toRank = FORWARD_RANK[to];
  if (fromRank === undefined || toRank === undefined) {
    return true;
  }
  return toRank > fromRank;
}
