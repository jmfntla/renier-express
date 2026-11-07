import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Length,
  Matches,
  Max,
  Min,
} from 'class-validator';

/**
 * Whether seeded rows carry the run tag.
 *
 * `tagged` is the historical behaviour and what teardown-by-tag needs. It also
 * means the rows are invisible to every ordinary caller: the repositories scope
 * reads to `test_run_id IS NULL` unless the request sends `X-Test-Run-Id`, and
 * the mobile app only sends that when `TEST_RUN_ID` is baked into the build. A
 * run that reports "booked 168 orders" next to an admin screen showing none is
 * this setting, not a failed seed.
 *
 * `live` writes untagged rows, so the seeded world shows up everywhere the real
 * one does. It requires an open restore point, because rolling that back is
 * then the only way to undo the run.
 */
export type SeedVisibility = 'tagged' | 'live';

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

  @ApiPropertyOptional({
    example: 70,
    minimum: 0,
    maximum: 100,
    description:
      'Percentage of bookings that run Metro Manila to Metro Manila (North ' +
      'Metro, Central Metro, Makati / BGC). The rest stay inside the ' +
      'provinces (Bulacan, Pampanga, Laguna, Cavite). The split is exact ' +
      "across the run, and members' saved addresses lean the same way. " +
      'Defaults to 50.',
  })
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(100)
  metroSharePercent?: number;

  @ApiPropertyOptional({
    example: 'live',
    enum: ['tagged', 'live'],
    description:
      '`tagged` (default) stamps every row with the run tag, which keeps ' +
      'teardown-by-tag working but hides the rows from the admin app and ' +
      'Swagger. `live` writes them untagged so they appear everywhere, and ' +
      'requires an open restore point to undo the run.',
  })
  @IsOptional()
  @IsIn(['tagged', 'live'])
  visibility?: SeedVisibility;
}

export class StartRestorePointDto {
  @ApiProperty({
    example: 'before the intra-day insertion test',
    description:
      'What this restore point marks. Shown in the panel, and required back ' +
      'verbatim as `confirmLabel` to roll it back.',
  })
  @IsString()
  @Length(3, 120)
  label!: string;
}

export class RollbackRestorePointDto {
  @ApiProperty({
    example: 'before the intra-day insertion test',
    description:
      'Must equal the restore point label. Guards against rolling back the ' +
      'wrong window.',
  })
  @IsString()
  confirmLabel!: string;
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
