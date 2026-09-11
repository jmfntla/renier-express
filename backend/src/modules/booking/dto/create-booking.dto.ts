import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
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
  PERSON_NAME_MIN_LENGTH,
  PERSON_NAME_PATTERN,
  PERSON_NAME_HAS_LETTERS,
  PERSON_NAME_MESSAGE,
  PHILIPPINE_MOBILE_MESSAGE,
  PHILIPPINE_MOBILE_PATTERN,
  trimmedString,
} from '../../../common/validation/input-rules';
import { ItemHandlingDto, optionalNumber, optionalTrimmedString } from './item-handling.dto';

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
export class CreateBookingDto extends ItemHandlingDto {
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
  pickupLat!: number;

  @ApiProperty({ example: 120.9942 })
  @Transform(optionalNumber)
  @IsNumber()
  @Min(-180)
  @Max(180)
  pickupLng!: number;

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
  dropoffLat!: number;

  @ApiProperty({ example: 121.0432 })
  @Transform(optionalNumber)
  @IsNumber()
  @Min(-180)
  @Max(180)
  dropoffLng!: number;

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

  @ApiPropertyOptional({ example: 'a1b2c3d4-e5f6-7890-abcd-ef1234567890' })
  @IsOptional()
  @IsUUID()
  recipientId?: string;

  @ApiProperty({ example: '2026-05-05T08:00:00.000Z' })
  @IsDateString()
  preferredPickupDate!: string;

  @ApiProperty({ example: '2026-05-05T17:00:00.000Z' })
  @IsDateString()
  preferredDeliveryDate!: string;

  @ApiPropertyOptional({ example: 'morning', enum: ['morning', 'afternoon', 'evening'] })
  @IsOptional()
  @IsIn(['morning', 'afternoon', 'evening'])
  timeWindowPreference?: 'morning' | 'afternoon' | 'evening';

  @ApiProperty({ example: 'Small parcel — documents and a laptop charger' })
  @Transform(trimmedString)
  @IsString()
  @MinLength(ITEM_DESCRIPTION_MIN_LENGTH)
  @MaxLength(ITEM_DESCRIPTION_MAX_LENGTH)
  itemDescription!: string;

  @ApiPropertyOptional({ example: 'item-photos/order123.jpg' })
  @IsOptional()
  @Transform(optionalTrimmedString)
  @IsString()
  @MaxLength(500)
  itemPhotoPath?: string;

  @ApiPropertyOptional({ example: 'https://storage.example.com/item-photos/order123.jpg' })
  @IsOptional()
  @Transform(optionalTrimmedString)
  @IsString()
  @MaxLength(1000)
  itemPhotoUrl?: string;

  @ApiPropertyOptional({
    example: true,
    description:
      'Whether the rider must collect payment from the recipient on delivery.',
  })
  @IsOptional()
  @IsBoolean()
  paymentOnDelivery?: boolean;

  @ApiPropertyOptional({
    example: 1500,
    description: 'Amount due for the item itself when payment is collected on delivery.',
  })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(COD_AMOUNT_MAX)
  codAmount?: number;

  @ApiPropertyOptional({
    example: 120,
    description: 'Additional delivery fee to collect from the recipient.',
  })
  @IsOptional()
  @Transform(optionalNumber)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(COD_AMOUNT_MAX)
  deliveryFeeAmount?: number;

  /** Sender display name — used by admin-created bookings to record the actual customer's name */
  @ApiPropertyOptional({ example: 'Juan dela Cruz' })
  @IsOptional()
  @Transform(optionalTrimmedString)
  @IsString()
  @MinLength(PERSON_NAME_MIN_LENGTH)
  @MaxLength(PERSON_NAME_MAX_LENGTH)
  @Matches(PERSON_NAME_PATTERN, { message: PERSON_NAME_MESSAGE })
  @Matches(PERSON_NAME_HAS_LETTERS, { message: PERSON_NAME_MESSAGE })
  senderName?: string;

  /** Sender contact — used by admin-created bookings */
  @ApiPropertyOptional({ example: '09181234567' })
  @IsOptional()
  @Transform(optionalTrimmedString)
  @IsString()
  @Matches(PHILIPPINE_MOBILE_PATTERN, { message: PHILIPPINE_MOBILE_MESSAGE })
  senderContact?: string;
}
