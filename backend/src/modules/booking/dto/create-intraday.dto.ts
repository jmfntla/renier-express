import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNumber, IsOptional, IsString } from 'class-validator';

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

  @ApiPropertyOptional({ example: 'afternoon' })
  @IsOptional()
  @IsString()
  timeWindowPreference?: string;
}
