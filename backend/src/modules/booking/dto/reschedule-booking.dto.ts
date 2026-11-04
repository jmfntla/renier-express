import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsDateString, ValidateIf } from 'class-validator';

export class RescheduleBookingDto {
  @ApiPropertyOptional({ example: '2026-06-20' })
  @ValidateIf((_object, value) => value !== undefined)
  @IsDateString()
  newDate?: string;

  @ApiPropertyOptional({ example: '2026-06-19' })
  @ValidateIf((_object, value) => value !== undefined)
  @IsDateString()
  pickupDate?: string;

  @ApiPropertyOptional({ example: '2026-06-20' })
  @ValidateIf((_object, value) => value !== undefined)
  @IsDateString()
  deliveryDate?: string;
}
