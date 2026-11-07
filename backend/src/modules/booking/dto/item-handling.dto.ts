import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsDefined,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

/** Creation requires a declared parcel no larger than 100 cm per side and 2 kg.
 * Storage stays nullable for historical orders; these rules apply only to input.
 */
export const ITEM_DIMENSION_MAX_CM = 100;
export const ITEM_WEIGHT_MAX_KG = 2;
export const HANDLING_NOTES_MAX_LENGTH = 300;

/**
 * An empty or whitespace-only string means "left blank", which for an optional
 * numeric field is undefined rather than NaN. Required measurements still
 * fail `@IsDefined`; other optional numeric fields reuse this transform.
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
  @ApiProperty({
    example: 30,
    minimum: 0.1,
    maximum: ITEM_DIMENSION_MAX_CM,
    description: 'Required length in cm.',
  })
  @Transform(optionalNumber)
  @IsDefined({ message: 'Length is required.' })
  @IsNumber(
    { maxDecimalPlaces: 2 },
    { message: 'Length must be a number with at most 2 decimal places.' },
  )
  @Min(0.1, { message: 'Length must be at least 0.1 cm.' })
  @Max(ITEM_DIMENSION_MAX_CM, { message: 'Each side can be at most 100 cm.' })
  itemLengthCm!: number;

  @ApiProperty({
    example: 20,
    minimum: 0.1,
    maximum: ITEM_DIMENSION_MAX_CM,
    description: 'Required width in cm.',
  })
  @Transform(optionalNumber)
  @IsDefined({ message: 'Width is required.' })
  @IsNumber(
    { maxDecimalPlaces: 2 },
    { message: 'Width must be a number with at most 2 decimal places.' },
  )
  @Min(0.1, { message: 'Width must be at least 0.1 cm.' })
  @Max(ITEM_DIMENSION_MAX_CM, { message: 'Each side can be at most 100 cm.' })
  itemWidthCm!: number;

  @ApiProperty({
    example: 15,
    minimum: 0.1,
    maximum: ITEM_DIMENSION_MAX_CM,
    description: 'Required height in cm.',
  })
  @Transform(optionalNumber)
  @IsDefined({ message: 'Height is required.' })
  @IsNumber(
    { maxDecimalPlaces: 2 },
    { message: 'Height must be a number with at most 2 decimal places.' },
  )
  @Min(0.1, { message: 'Height must be at least 0.1 cm.' })
  @Max(ITEM_DIMENSION_MAX_CM, { message: 'Each side can be at most 100 cm.' })
  itemHeightCm!: number;

  @ApiProperty({
    example: 1.5,
    minimum: 0.01,
    maximum: ITEM_WEIGHT_MAX_KG,
    description: 'Required weight in kg, with at most 3 decimal places.',
  })
  @Transform(optionalNumber)
  @IsDefined({ message: 'Weight is required.' })
  @IsNumber(
    { maxDecimalPlaces: 3 },
    { message: 'Weight must be a number with at most 3 decimal places.' },
  )
  @Min(0.01, { message: 'Weight must be at least 0.01 kg.' })
  @Max(ITEM_WEIGHT_MAX_KG, { message: 'Weight can be at most 2 kg.' })
  itemWeightKg!: number;

  @ApiPropertyOptional({
    example: true,
    description: 'Contents are breakable.',
  })
  @IsOptional()
  @IsBoolean()
  isFragile?: boolean;

  @ApiPropertyOptional({
    example: false,
    description:
      'Time- or temperature-sensitive contents (food, flowers, medicine).',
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
