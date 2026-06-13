import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsOptional, IsString } from 'class-validator';

export class UpdateStatusDto {
  @ApiProperty({
    example: 'picked_up',
    enum: [
      'order_placed', 'confirmed', 'batched', 'assigned', 'out_for_pickup',
      'picked_up', 'in_transit', 'arrived_at_hub', 'out_for_delivery',
      'delivered', 'failed_attempt', 'rescheduled', 'returned_to_sender', 'cancelled',
    ],
  })
  @IsString()
  @IsIn([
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
    'cancelled',
  ])
  toStatus!:
    | 'order_placed'
    | 'confirmed'
    | 'batched'
    | 'assigned'
    | 'out_for_pickup'
    | 'picked_up'
    | 'in_transit'
    | 'arrived_at_hub'
    | 'out_for_delivery'
    | 'delivered'
    | 'failed_attempt'
    | 'rescheduled'
    | 'returned_to_sender'
    | 'cancelled';

  @ApiPropertyOptional({ example: 'Picked up from sender at front desk' })
  @IsOptional()
  @IsString()
  remarks?: string;
}
