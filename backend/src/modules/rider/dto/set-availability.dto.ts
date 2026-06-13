import { IsBoolean } from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';

export class SetAvailabilityDto {
  @IsBoolean()
  @ApiProperty({ description: 'Set to true to go online, false to go offline' })
  isAvailable!: boolean;
}
