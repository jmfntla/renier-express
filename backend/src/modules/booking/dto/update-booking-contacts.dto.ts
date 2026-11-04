import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsString,
  Matches,
  MaxLength,
  MinLength,
  ValidateIf,
} from 'class-validator';
import {
  PERSON_NAME_MIN_LENGTH,
  PERSON_NAME_MAX_LENGTH,
  PERSON_NAME_PATTERN,
  PERSON_NAME_HAS_LETTERS,
  PERSON_NAME_MESSAGE,
  PHILIPPINE_MOBILE_PATTERN,
  PHILIPPINE_MOBILE_MESSAGE,
  trimmedString,
} from '../../../common/validation/input-rules';

export class UpdateBookingContactsDto {
  @ApiPropertyOptional({ example: 'Maria Santos' })
  @ValidateIf((_object, value) => value !== undefined)
  @Transform(trimmedString)
  @IsString()
  @MinLength(PERSON_NAME_MIN_LENGTH)
  @MaxLength(PERSON_NAME_MAX_LENGTH)
  @Matches(PERSON_NAME_PATTERN, { message: PERSON_NAME_MESSAGE })
  @Matches(PERSON_NAME_HAS_LETTERS, { message: PERSON_NAME_MESSAGE })
  pickupContactName?: string;

  @ApiPropertyOptional({ example: '09181234567' })
  @ValidateIf((_object, value) => value !== undefined)
  @Transform(trimmedString)
  @IsString()
  @Matches(PHILIPPINE_MOBILE_PATTERN, { message: PHILIPPINE_MOBILE_MESSAGE })
  pickupContactNumber?: string;

  @ApiPropertyOptional({ example: 'Maria Santos' })
  @ValidateIf((_object, value) => value !== undefined)
  @Transform(trimmedString)
  @IsString()
  @MinLength(PERSON_NAME_MIN_LENGTH)
  @MaxLength(PERSON_NAME_MAX_LENGTH)
  @Matches(PERSON_NAME_PATTERN, { message: PERSON_NAME_MESSAGE })
  @Matches(PERSON_NAME_HAS_LETTERS, { message: PERSON_NAME_MESSAGE })
  deliveryContactName?: string;

  @ApiPropertyOptional({ example: '09181234567' })
  @ValidateIf((_object, value) => value !== undefined)
  @Transform(trimmedString)
  @IsString()
  @Matches(PHILIPPINE_MOBILE_PATTERN, { message: PHILIPPINE_MOBILE_MESSAGE })
  deliveryContactNumber?: string;
}
