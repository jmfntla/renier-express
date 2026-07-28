import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Min,
  ValidateNested,
} from 'class-validator';

export class ImportTrainingRowDto {
  @ApiPropertyOptional({ example: 'legacy-0001' })
  @IsOptional()
  @IsString()
  orderId?: string;

  @ApiProperty({ example: '2026-05-14', description: 'Delivery date (YYYY-MM-DD)' })
  @IsString()
  @Matches(/^\d{4}-\d{2}-\d{2}$/, {
    message: 'bookingDate must be in YYYY-MM-DD format',
  })
  bookingDate!: string;

  @ApiPropertyOptional({
    example: 23,
    description: 'Total bookings recorded on that date (for demand forecasting)',
  })
  @IsOptional()
  @IsInt()
  @Min(0)
  bookingCountForDate?: number;

  @ApiPropertyOptional({ example: 12.4 })
  @IsOptional()
  @IsNumber()
  @Min(0)
  distanceKm?: number;

  @ApiPropertyOptional({ example: 2, description: '0 (Sunday) - 6 (Saturday)' })
  @IsOptional()
  @IsInt()
  @Min(0)
  dayOfWeek?: number;

  @ApiPropertyOptional({ example: 14, description: '0-23, Philippine time' })
  @IsOptional()
  @IsInt()
  @Min(0)
  hourOfDay?: number;

  @ApiPropertyOptional({ example: 1 })
  @IsOptional()
  @IsInt()
  areaCluster?: number;

  @ApiPropertyOptional({ example: 8 })
  @IsOptional()
  @IsInt()
  @Min(0)
  batchSize?: number;

  @ApiPropertyOptional({ example: 3 })
  @IsOptional()
  @IsInt()
  @Min(0)
  stopSequencePosition?: number;

  @ApiPropertyOptional({
    example: 42,
    description:
      'Minutes from out-for-delivery to delivered (for ETA training)',
  })
  @IsOptional()
  @IsNumber()
  @Min(0)
  actualDeliveryDurationMinutes?: number;
}

export class ImportTrainingDataDto {
  @ApiProperty({ type: [ImportTrainingRowDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ImportTrainingRowDto)
  rows!: ImportTrainingRowDto[];
}
