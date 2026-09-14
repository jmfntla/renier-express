import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNumber, IsOptional, IsString } from 'class-validator';

export class RecordLocationDto {
  @ApiPropertyOptional({ example: 'a1b2c3d4-e5f6-7890-abcd-ef1234567890' })
  @IsOptional()
  @IsString()
  riderId?: string;

  @ApiProperty({ example: 14.5547 })
  @IsNumber()
  lat!: number;

  @ApiProperty({ example: 121.0244 })
  @IsNumber()
  lng!: number;

  @ApiPropertyOptional({ example: 10.5 })
  @IsOptional()
  @IsNumber()
  accuracy?: number;

  @ApiPropertyOptional({ example: 180.0 })
  @IsOptional()
  @IsNumber()
  heading?: number;

  @ApiPropertyOptional({ example: 25.3 })
  @IsOptional()
  @IsNumber()
  speed?: number;

  /**
   * Must carry a timezone designator (Z or +HH:MM). A naive local string is
   * ambiguous, so the server ignores it and stamps the fix with its own clock.
   */
  @ApiPropertyOptional({
    example: '2026-05-05T10:30:00.000Z',
    description:
      'When the fix was taken, ISO-8601 with a timezone designator. Values without one, or ahead of server time, are ignored in favour of the server clock.',
  })
  @IsOptional()
  @IsString()
  recordedAt?: string;
}
