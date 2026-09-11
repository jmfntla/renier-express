import { OrderStatus } from '../../store/types';

export const STATUS_TRANSITIONS: Record<OrderStatus, OrderStatus[]> = {
  order_placed: ['confirmed', 'cancelled'],
  confirmed: ['batched', 'cancelled'],
  batched: ['assigned', 'cancelled'],
  // `assigned -> batched` is the undo edge for confirming a batch. Confirming
  // walks every order on the batch to `assigned`; unconfirming has to put them
  // back, and `batched` is where they came from — the batch still exists and
  // still holds their stops, it simply is not dispatched any more. The edge is
  // only legal while no rider has started the batch, which BatchService gates
  // with `hasRiderStarted` before it transitions anything; the table cannot
  // express that condition, so it permits the edge and the caller enforces it.
  assigned: ['out_for_pickup', 'out_for_delivery', 'cancelled', 'batched'],
  out_for_pickup: ['picked_up', 'cancelled'],
  picked_up: ['in_transit', 'arrived_at_hub'],
  in_transit: ['arrived_at_hub', 'out_for_delivery', 'failed_attempt'],
  arrived_at_hub: ['batched', 'out_for_delivery'],
  out_for_delivery: ['delivered', 'failed_attempt', 'returned_to_sender'],
  delivered: [],
  failed_attempt: ['rescheduled', 'returned_to_sender'],
  rescheduled: ['confirmed', 'batched'],
  returned_to_sender: [],
  cancelled: [],
};

/**
 * Statuses that mean the parcel is already in the rider's hands.
 *
 * `assigned -> out_for_delivery` is a legal edge, so an order can reach the
 * delivery leg without ever passing through `picked_up`. When it does, its
 * pickup stop is finished in fact but not in data, and everything that counts
 * open stops (batch progress, the rider's route, the stop screen's action
 * map) keeps treating it as outstanding work nobody can perform (F40).
 *
 * `failed_attempt` and `returned_to_sender` belong here too: both describe a
 * parcel that was collected and then could not be handed over. `rescheduled`
 * is reachable only from `failed_attempt`, so an order that gets there has
 * already passed through this set.
 */
export const POST_PICKUP_STATUSES: OrderStatus[] = [
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'returned_to_sender',
];

/** True when `status` means the pickup leg is behind the order. */
export function isPostPickupStatus(status: OrderStatus): boolean {
  return POST_PICKUP_STATUSES.includes(status);
}

/**
 * Statuses whose stops are still waiting to be put on a batch.
 *
 * `confirmed` is an order waiting for its pickup leg; `arrived_at_hub` is the
 * same order waiting for its delivery leg. Every other status either has no
 * outstanding stop to dispatch or must never be dispatched at all — most
 * importantly `cancelled`, whose stops stay in the table with their original
 * date and no batch, so any filter that looks only at "scheduled for this date
 * and unbatched" will happily hand a rider a parcel the sender called off.
 *
 * `rescheduled` is deliberately absent: the reschedule path transitions
 * straight on to `confirmed`, so no order rests there holding an open stop.
 */
export const BATCHABLE_ORDER_STATUSES: OrderStatus[] = [
  'confirmed',
  'arrived_at_hub',
];

/** True when `status` means the order still has stops to batch. */
export function isBatchableStatus(status: OrderStatus): boolean {
  return BATCHABLE_ORDER_STATUSES.includes(status);
}

/**
 * Statuses that occupy a slot in a date's delivery capacity.
 *
 * Capacity is a promise about one day's delivery workload, so the question for
 * each status is whether that day's work still has to happen — or already did.
 *
 * `cancelled` is the only status that frees a slot: the parcel is called off,
 * nobody drives to it, and its row would otherwise keep a live booking out of
 * the day forever (F41). Cancelled rows keep their original
 * `preferred_delivery_date`, so a plain count of the date never shrinks.
 *
 * `failed_attempt` and `returned_to_sender` deliberately stay in: the parcel
 * came back, but the rider's day was spent on it all the same, and pretending
 * otherwise would let a new booking onto a day that is already full. It is
 * also close to moot in practice — an order only reaches either status on or
 * after its delivery date, so the slot it holds is on a day nobody can book
 * into any more, and the reschedule path moves `preferred_delivery_date` to
 * the new day rather than leaving the order counted against the old one.
 */
export const CAPACITY_CONSUMING_ORDER_STATUSES: OrderStatus[] = [
  'order_placed',
  'confirmed',
  'batched',
  'assigned',
  'out_for_pickup',
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'rescheduled',
  'returned_to_sender',
];

/** True when `status` means the order holds a slot on its delivery date. */
export function consumesDeliveryCapacity(status: OrderStatus): boolean {
  return CAPACITY_CONSUMING_ORDER_STATUSES.includes(status);
}

/**
 * Statuses that mean a rider has already begun working the order.
 *
 * This is the test for whether a confirmed batch can still be pulled back:
 * once any order on it has left `assigned`, someone is out on the road acting
 * on the assignment, and unconfirming would rewrite work that has already
 * happened.
 *
 * `out_for_pickup` is the first status a rider can reach on their own, so it
 * opens the set. `arrived_at_hub` looks like a waiting state — and is one for
 * an order between its two legs — but an order can only reach it by being
 * picked up first, so on a confirmed batch it still means the pickup leg was
 * worked. `rescheduled` is reachable only from `failed_attempt`, which is
 * reachable only after a delivery attempt, so it belongs here too.
 *
 * `cancelled` is deliberately absent. A cancelled order on a batch is not work
 * in progress — it is work that will never happen — so it must not be what
 * keeps an admin from correcting the rest of the batch.
 */
export const RIDER_STARTED_STATUSES: OrderStatus[] = [
  'out_for_pickup',
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'rescheduled',
  'returned_to_sender',
];

/** True when `status` means a rider has already started on the order. */
export function hasRiderStarted(status: OrderStatus): boolean {
  return RIDER_STARTED_STATUSES.includes(status);
}
