import { OrderStatus } from '../../store/types';

export const STATUS_TRANSITIONS: Record<OrderStatus, OrderStatus[]> = {
  order_placed: ['confirmed', 'cancelled'],
  confirmed: ['batched', 'cancelled'],
  batched: ['assigned', 'cancelled'],
  assigned: ['out_for_pickup', 'out_for_delivery', 'cancelled'],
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
