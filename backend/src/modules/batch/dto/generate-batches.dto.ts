import { ApiProperty } from '@nestjs/swagger';
import { IsDateString } from 'class-validator';

export class GenerateBatchesDto {
  @ApiProperty({ example: '2026-05-05' })
  @IsDateString()
  date!: string;
}
