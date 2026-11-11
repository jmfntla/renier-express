import { Order, Stop } from '../../store/types';

/**
 * A stop generation left without a batch, with the order fields the admin
 * needs to place it by hand.
 *
 * The booking's pickup and delivery dates are part of that: a same-day
 * delivery may only join the batch holding its pickup (BatchService.moveStop
 * refuses anything else), and the app can only offer the right batches if it
 * can tell a same-day delivery apart. The batch detail payload already carries
 * both dates; this list used to drop them.
 *
 * `pickupBatchId` names the batch holding the order's pickup, which is where a
 * same-day delivery has to go.
 */
export function describeUnassignedStop(
  stop: Stop,
  order: Order | undefined,
  pickupBatchId?: string | null,
) {
  return {
    ...stop,
    referenceCode: order?.referenceCode,
    recipientName: order?.recipientName,
    pickupAddress: order?.pickupAddress,
    dropoffAddress: order?.dropoffAddress,
    itemDescription: order?.itemDescription,
    preferredPickupDate: order?.preferredPickupDate,
    preferredDeliveryDate: order?.preferredDeliveryDate,
    // For a delivery: the batch its pickup is in. A same-day delivery can only
    // join that batch, so this is the one place the app should offer.
    pickupBatchId: stop.type === 'delivery' ? (pickupBatchId ?? null) : null,
  };
}
