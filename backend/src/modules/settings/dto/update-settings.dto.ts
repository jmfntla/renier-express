import { ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsInt,
  IsOptional,
  IsString,
  Matches,
  Max,
  Min,
} from 'class-validator';

export class UpdateSettingsDto {
  @ApiPropertyOptional({ example: 100, description: 'Flat delivery fee in PHP' })
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(100000)
  deliveryFeePhp?: number;

  @ApiPropertyOptional({
    example: 50,
    description: 'Rider commission per completed delivery in PHP',
  })
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(100000)
  riderCommissionPhp?: number;

  @ApiPropertyOptional({
    example: '20:00',
    description: 'Daily booking cutoff time (24h HH:mm, Philippine time)',
  })
  @IsOptional()
  @IsString()
  @Matches(/^([01]\d|2[0-3]):[0-5]\d$/, {
    message: 'cutoffTime must be in HH:mm 24-hour format',
  })
  cutoffTime?: string;

  @ApiPropertyOptional({
    example: 150,
    description: 'Maximum number of stops accepted per day',
  })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(9999)
  dailyCapacity?: number;
}
