import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsNumber,
  IsOptional,
  IsPositive,
  IsString,
  Matches,
} from 'class-validator';

export class RecordRemittanceDto {
  @ApiProperty({ example: 3200, description: 'Cash handed in, in PHP' })
  @IsNumber()
  @IsPositive()
  amountPhp!: number;

  @ApiPropertyOptional({
    example: '2026-09-01',
    description:
      'Date the cash was handed in (Philippine date). Defaults to today.',
  })
  @IsOptional()
  @IsString()
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'remittedOn must be YYYY-MM-DD' })
  remittedOn?: string;

  @ApiPropertyOptional({ example: 'Handed to office, counted with Ana' })
  @IsOptional()
  @IsString()
  note?: string;
}
