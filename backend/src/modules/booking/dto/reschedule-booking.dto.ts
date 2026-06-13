import { ApiProperty } from '@nestjs/swagger';
import { IsDateString } from 'class-validator';

export class RescheduleBookingDto {
  @ApiProperty({
    example: '2026-06-20',
    description: 'New preferred delivery date (ISO date, Philippine time)',
  })
  @IsDateString()
  newDate!: string;
}
