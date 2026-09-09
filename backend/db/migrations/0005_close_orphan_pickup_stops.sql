-- F40: pickup stops left open on orders that already moved past pickup.
--
-- `assigned -> out_for_delivery` is a legal transition, so an order can reach
-- the delivery leg without ever passing through `picked_up`. Until now the
-- status service only closed the pickup stop on `picked_up` / `arrived_at_hub`,
-- so every order that took the shortcut kept an open pickup stop that nothing
-- could ever close:
--
--   * batch and route counters kept counting it as remaining work, which is
--     why a rider's home screen advertised "0 of 4 completed / 4 stops
--     remaining" for a batch whose orders were already out for delivery;
--   * the rider's stop screen had no action to offer for it -- there is none
--     for a pickup whose order has moved on -- so following the "Continue
--     Pickup" call to action reached a note field and a dead end.
--
-- The write path is fixed in `status.service.ts`. This closes the rows that
-- were already written that way.

UPDATE stops s
SET
  is_completed = true,
  -- Best available timestamp: when the order actually crossed into a
  -- post-pickup status. Falls back to the stop's own scheduled date so the
  -- column is never left null on a completed stop.
  completed_at = COALESCE(
    (
      SELECT MIN(h.created_at)
      FROM order_status_history h
      WHERE h.order_id = s.order_id
        AND h.to_status IN (
          'picked_up', 'in_transit', 'arrived_at_hub',
          'out_for_delivery', 'delivered',
          'failed_attempt', 'returned_to_sender'
        )
    ),
    s.scheduled_date::timestamptz
  ),
  rider_remarks = COALESCE(
    NULLIF(btrim(s.rider_remarks), ''),
    'Closed automatically: the order advanced past pickup without a separate pickup step.'
  )
FROM orders o
WHERE o.id = s.order_id
  AND s.type = 'pickup'
  AND s.is_completed = false
  AND o.current_status IN (
    'picked_up', 'in_transit', 'arrived_at_hub',
    'out_for_delivery', 'delivered',
    'failed_attempt', 'returned_to_sender'
  );
