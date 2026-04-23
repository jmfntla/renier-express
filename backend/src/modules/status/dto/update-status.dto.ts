import { IsIn, IsOptional, IsString } from 'class-validator';

export class UpdateStatusDto {
  @IsString()
  @IsIn([
    'order_placed',
    'confirmed',
    'batched',
    'assigned',
    'picked_up',
    'in_transit',
    'arrived_at_hub',
    'out_for_delivery',
    'delivered',
    'failed_attempt',
    'rescheduled',
    'returned_to_sender',
    'cancelled',
  ])
  toStatus!:
    | 'order_placed'
    | 'confirmed'
    | 'batched'
    | 'assigned'
    | 'picked_up'
    | 'in_transit'
    | 'arrived_at_hub'
    | 'out_for_delivery'
    | 'delivered'
    | 'failed_attempt'
    | 'rescheduled'
    | 'returned_to_sender'
    | 'cancelled';

  @IsOptional()
  @IsString()
  remarks?: string;
}
