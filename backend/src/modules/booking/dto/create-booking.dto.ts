import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Min,
} from 'class-validator';

export class CreateBookingDto {
  @ApiProperty({ example: '456 Taft Ave, Ermita, Manila' })
  @IsString()
  pickupAddress!: string;

  @ApiProperty({ example: 14.5672 })
  @IsNumber()
  pickupLat!: number;

  @ApiProperty({ example: 120.9942 })
  @IsNumber()
  pickupLng!: number;

  @ApiProperty({ example: '789 EDSA, Quezon City' })
  @IsString()
  dropoffAddress!: string;

  @ApiProperty({ example: 14.6349 })
  @IsNumber()
  dropoffLat!: number;

  @ApiProperty({ example: 121.0432 })
  @IsNumber()
  dropoffLng!: number;

  @ApiProperty({ example: 'Maria Santos' })
  @IsString()
  recipientName!: string;

  @ApiProperty({ example: '09181234567' })
  @IsString()
  recipientContact!: string;

  @ApiPropertyOptional({ example: 'a1b2c3d4-e5f6-7890-abcd-ef1234567890' })
  @IsOptional()
  @IsUUID()
  recipientId?: string;

  @ApiProperty({ example: '2026-05-05T08:00:00.000Z' })
  @IsDateString()
  preferredPickupDate!: string;

  @ApiProperty({ example: '2026-05-05T17:00:00.000Z' })
  @IsDateString()
  preferredDeliveryDate!: string;

  @ApiPropertyOptional({ example: 'morning', enum: ['morning', 'afternoon', 'evening'] })
  @IsOptional()
  @IsIn(['morning', 'afternoon', 'evening'])
  timeWindowPreference?: 'morning' | 'afternoon' | 'evening';

  @ApiProperty({ example: 'Small parcel — documents and a laptop charger' })
  @IsString()
  itemDescription!: string;

  @ApiPropertyOptional({ example: 'item-photos/order123.jpg' })
  @IsOptional()
  @IsString()
  itemPhotoPath?: string;

  @ApiPropertyOptional({ example: 'https://storage.example.com/item-photos/order123.jpg' })
  @IsOptional()
  @IsString()
  itemPhotoUrl?: string;

  @ApiPropertyOptional({
    example: true,
    description:
      'Whether the rider must collect payment from the recipient on delivery.',
  })
  @IsOptional()
  @IsBoolean()
  paymentOnDelivery?: boolean;

  @ApiPropertyOptional({
    example: 1500,
    description: 'Amount due for the item itself when payment is collected on delivery.',
  })
  @IsOptional()
  @IsNumber()
  @Min(0)
  codAmount?: number;

  @ApiPropertyOptional({
    example: 120,
    description: 'Additional delivery fee to collect from the recipient.',
  })
  @IsOptional()
  @IsNumber()
  @Min(0)
  deliveryFeeAmount?: number;

  /** Sender display name — used by admin-created bookings to record the actual customer's name */
  @ApiPropertyOptional({ example: 'Juan dela Cruz' })
  @IsOptional()
  @IsString()
  senderName?: string;

  /** Sender contact — used by admin-created bookings */
  @ApiPropertyOptional({ example: '09181234567' })
  @IsOptional()
  @IsString()
  senderContact?: string;
}
