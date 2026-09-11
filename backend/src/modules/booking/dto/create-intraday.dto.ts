import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsDateString,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';
import {
  ADDRESS_MAX_LENGTH,
  ADDRESS_MIN_LENGTH,
  COD_AMOUNT_MAX,
  ITEM_DESCRIPTION_MAX_LENGTH,
  ITEM_DESCRIPTION_MIN_LENGTH,
  PERSON_NAME_MAX_LENGTH,
  PERSON_NAME_HAS_LETTERS,
  PERSON_NAME_MESSAGE,
  PERSON_NAME_MIN_LENGTH,
  PERSON_NAME_PATTERN,
  PHILIPPINE_MOBILE_MESSAGE,
  PHILIPPINE_MOBILE_PATTERN,
  trimmedString,
} from '../../../common/validation/input-rules';
import { ItemHandlingDto, optionalNumber } from './item-handling.dto';

/**
 * Coordinates carry a range check but deliberately no `maxDecimalPlaces`.
 *
 * A latitude is a double, and any arithmetic on one produces representation
 * noise: `14.847 + 0.001` is `14.847999999999999`, fifteen decimal places.
 * Capping the places rejected perfectly good pins from anything that computed
 * or interpolated a position -- a map drag, a GPS fix, a test fixture -- with
 * a message ("must be a number conforming to the specified constraints") that
 * named nothing the caller could fix. The range is the constraint that means
 * something on a coordinate; the decimal count never was.
 */
export class CreateIntradayDto extends ItemHandlingDto {
  @ApiProperty({ example: 'Maria Santos' })
  @Transform(trimmedString)
  @IsString()
  @MinLength(PERSON_NAME_MIN_LENGTH)
  @MaxLength(PERSON_NAME_MAX_LENGTH)
  @Matches(PERSON_NAME_PATTERN, { message: PERSON_NAME_MESSAGE })
  @Matches(PERSON_NAME_HAS_LETTERS, { message: PERSON_NAME_MESSAGE })
  recipientName!: string;

  @ApiProperty({ example: '09181234567' })
  @Transform(trimmedString)
  @IsString()
  @Matches(PHILIPPINE_MOBILE_PATTERN, { message: PHILIPPINE_MOBILE_MESSAGE })
  recipientContact!: string;

  @ApiProperty({ example: '456 Taft Ave, Ermita, Manila' })
  @Transform(trimmedString)
  @IsString()
  @MinLength(ADDRESS_MIN_LENGTH)
  @MaxLength(ADDRESS_MAX_LENGTH)
  pickupAddress!: string;

  @ApiProperty({ example: 14.5672 })
  @Transform(optionalNumber)
  @IsNumber()
  @Min(-90)
  @Max(90)
  pickupLatitude!: number;

  @ApiProperty({ example: 120.9942 })
  @Transform(optionalNumber)
  @IsNumber()
  @Min(-180)
  @Max(180)
  pickupLongitude!: number;

  @ApiProperty({ example: '789 EDSA, Quezon City' })
  @Transform(trimmedString)
  @IsString()
  @MinLength(ADDRESS_MIN_LENGTH)
  @MaxLength(ADDRESS_MAX_LENGTH)
  dropoffAddress!: string;

  @ApiProperty({ example: 14.6349 })
  @Transform(optionalNumber)
  @IsNumber()
  @Min(-90)
  @Max(90)
  dropoffLatitude!: number;

  @ApiProperty({ example: 121.0432 })
  @Transform(optionalNumber)
  @IsNumber()
  @Min(-180)
  @Max(180)
  dropoffLongitude!: number;

  @ApiProperty({ example: 'Urgent envelope — legal documents' })
  @Transform(trimmedString)
  @IsString()
  @MinLength(ITEM_DESCRIPTION_MIN_LENGTH)
  @MaxLength(ITEM_DESCRIPTION_MAX_LENGTH)
  itemDescription!: string;

  @ApiPropertyOptional({
    example: '2026-05-06T00:00:00.000Z',
    description:
      'Requested delivery date. May be today or a later date even though pickup is today. Defaults to today for older clients.',
  })
  @IsOptional()
  @IsDateString()
  preferredDeliveryDate?: string;

  @ApiPropertyOptional({
    example: true,
    description:
      'Whether the rider must collect payment from the recipient on delivery.',
  })
  @IsOptional()
  @IsBoolean()
  paymentOnDelivery?: boolean;

  @ApiPropertyOptional({ example: 1500 })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(COD_AMOUNT_MAX)
  codAmount?: number;

  @ApiPropertyOptional({ example: 120 })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(COD_AMOUNT_MAX)
  deliveryFeeAmount?: number;
}
