import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsBoolean, IsNumber, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';

/**
 * Declared parcel handling, shared by the scheduled and same-day booking DTOs
 * so the two paths cannot drift into accepting different bounds for the same
 * column.
 *
 * Bounds match the CHECK constraint added in `0007_item_handling.sql`: a
 * dimension is a measurement, so zero is not "unknown" -- it is wrong, and
 * rejecting it here turns a constraint violation (a 500) into a field error
 * the member can act on.
 */
export const ITEM_DIMENSION_MAX_CM = 300;
export const ITEM_WEIGHT_MAX_KG = 100;
export const HANDLING_NOTES_MAX_LENGTH = 300;

/**
 * An empty or whitespace-only string means "left blank", which for an optional
 * numeric field is undefined rather than NaN. Without this a client that sends
 * `""` for an untouched dimension field fails `@IsNumber` instead of being
 * treated as undeclared.
 */
export function optionalNumber({ value }: { value: unknown }): unknown {
  if (value === null || value === undefined) {
    return undefined;
  }
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (trimmed === '') {
      return undefined;
    }
    const parsed = Number(trimmed);
    return Number.isFinite(parsed) ? parsed : value;
  }
  return value;
}

/** Same idea for optional free text: whitespace is not a handling instruction. */
export function optionalTrimmedString({ value }: { value: unknown }): unknown {
  if (typeof value !== 'string') {
    return value;
  }
  const trimmed = value.trim();
  return trimmed === '' ? undefined : trimmed;
}

export class ItemHandlingDto {
  @ApiPropertyOptional({
    example: 30,
    description: 'Longest side in centimetres. Omit when undeclared.',
  })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.1)
  @Max(ITEM_DIMENSION_MAX_CM)
  itemLengthCm?: number;

  @ApiPropertyOptional({ example: 20 })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.1)
  @Max(ITEM_DIMENSION_MAX_CM)
  itemWidthCm?: number;

  @ApiPropertyOptional({ example: 15 })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.1)
  @Max(ITEM_DIMENSION_MAX_CM)
  itemHeightCm?: number;

  @ApiPropertyOptional({ example: 2.5, description: 'Declared weight in kilograms.' })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  @Max(ITEM_WEIGHT_MAX_KG)
  itemWeightKg?: number;

  @ApiPropertyOptional({ example: true, description: 'Contents are breakable.' })
  @IsOptional()
  @IsBoolean()
  isFragile?: boolean;

  @ApiPropertyOptional({
    example: false,
    description: 'Time- or temperature-sensitive contents (food, flowers, medicine).',
  })
  @IsOptional()
  @IsBoolean()
  isPerishable?: boolean;

  @ApiPropertyOptional({
    example: false,
    description: 'The parcel must not be laid on its side.',
  })
  @IsOptional()
  @IsBoolean()
  keepUpright?: boolean;

  @ApiPropertyOptional({
    example: 'The handle is taped -- lift from underneath.',
    description: 'Handling instruction that does not fit the flags.',
  })
  @IsOptional()
  @Transform(optionalTrimmedString)
  @IsString()
  @MaxLength(HANDLING_NOTES_MAX_LENGTH)
  handlingNotes?: string;
}
