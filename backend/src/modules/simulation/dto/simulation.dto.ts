import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsDateString,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  Min,
} from 'class-validator';

export class AdvanceClockDto {
  @ApiPropertyOptional({
    example: 1,
    description: 'Days to advance (may be negative).',
  })
  @IsOptional()
  @IsNumber()
  @Min(-365)
  @Max(365)
  days?: number;

  @ApiPropertyOptional({ example: 6 })
  @IsOptional()
  @IsNumber()
  @Min(-8760)
  @Max(8760)
  hours?: number;

  @ApiPropertyOptional({ example: 30 })
  @IsOptional()
  @IsNumber()
  @Min(-525600)
  @Max(525600)
  minutes?: number;
}

export class SetClockDto {
  @ApiProperty({ example: '2026-09-20T09:00:00+08:00' })
  @IsDateString()
  target!: string;
}

export class StartRunDto {
  @ApiProperty({
    example: 'sim-2026-09-08-a',
    description:
      'Run tag. Every row written during the run carries it, and teardown ' +
      'deletes exactly this tag. Minimum 8 characters.',
  })
  @IsString()
  @Matches(/^[a-z0-9][a-z0-9-]{7,63}$/, {
    message:
      'Tag must be 8-64 characters of lowercase letters, digits and hyphens',
  })
  tag!: string;

  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @IsBoolean()
  dryRun?: boolean;

  @ApiPropertyOptional({ example: 20260908 })
  @IsOptional()
  @IsInt()
  seed?: number;

  @ApiPropertyOptional({ example: 14 })
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(60)
  daysBack?: number;

  @ApiPropertyOptional({ example: 3 })
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(30)
  daysForward?: number;

  @ApiPropertyOptional({ example: 15 })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(15)
  memberCount?: number;

  @ApiPropertyOptional({ example: 12 })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(60)
  ordersPerDay?: number;
}

export class TeardownDto {
  @ApiProperty({ example: 'sim-2026-09-08-a' })
  @IsString()
  @Matches(/^[a-z0-9][a-z0-9-]{7,63}$/, {
    message:
      'Tag must be 8-64 characters of lowercase letters, digits and hyphens',
  })
  tag!: string;

  @ApiProperty({
    example: 'sim-2026-09-08-a',
    description: 'Must equal `tag`. Guards against a mistyped teardown.',
  })
  @IsString()
  confirmTag!: string;
}
