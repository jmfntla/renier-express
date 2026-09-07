import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsDateString,
  IsNumber,
  IsOptional,
  IsString,
  Min,
} from 'class-validator';

export class CreateIntradayDto {
  @ApiProperty({ example: 'Maria Santos' })
  @IsString()
  recipientName!: string;

  @ApiProperty({ example: '09181234567' })
  @IsString()
  recipientContact!: string;

  @ApiProperty({ example: '456 Taft Ave, Ermita, Manila' })
  @IsString()
  pickupAddress!: string;

  @ApiProperty({ example: 14.5672 })
  @IsNumber()
  pickupLatitude!: number;

  @ApiProperty({ example: 120.9942 })
  @IsNumber()
  pickupLongitude!: number;

  @ApiProperty({ example: '789 EDSA, Quezon City' })
  @IsString()
  dropoffAddress!: string;

  @ApiProperty({ example: 14.6349 })
  @IsNumber()
  dropoffLatitude!: number;

  @ApiProperty({ example: 121.0432 })
  @IsNumber()
  dropoffLongitude!: number;

  @ApiProperty({ example: 'Urgent envelope — legal documents' })
  @IsString()
  itemDescription!: string;

  @ApiPropertyOptional({
    example: '2026-05-06T00:00:00.000Z',
    description:
      'Requested delivery date. May be today or a later date even though pickup is today. Defaults to today for older clients.',
  })
  @IsOptional()
  @IsDateString()
  preferredDeliveryDate?: string;

  @ApiPropertyOptional({
    example: true,
    description:
      'Whether the rider must collect payment from the recipient on delivery.',
  })
  @IsOptional()
  @IsBoolean()
  paymentOnDelivery?: boolean;

  @ApiPropertyOptional({ example: 1500 })
  @IsOptional()
  @IsNumber()
  @Min(0)
  codAmount?: number;

  @ApiPropertyOptional({ example: 120 })
  @IsOptional()
  @IsNumber()
  @Min(0)
  deliveryFeeAmount?: number;
}
