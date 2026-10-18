import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsNotEmpty, IsString, MaxLength } from 'class-validator';
import {
  REJECTION_REASON_MAX_LENGTH,
  REJECTION_REASON_REQUIRED_MESSAGE,
  trimmedString,
} from '../../../common/validation/input-rules';

/**
 * Rejection is the one member-review action the member has to act on, so the
 * reason is required: it is shown to them on the rejected screen and in the
 * notification. Suspension keeps its optional reason in `VerifyUserDto`.
 */
export class RejectMemberDto {
  @ApiProperty({
    example: 'Invalid DCPH ID photo - blurry image',
    description:
      'Shown to the member. Required; surrounding whitespace is trimmed.',
    maxLength: REJECTION_REASON_MAX_LENGTH,
  })
  @Transform(trimmedString)
  @IsString({ message: REJECTION_REASON_REQUIRED_MESSAGE })
  @IsNotEmpty({ message: REJECTION_REASON_REQUIRED_MESSAGE })
  @MaxLength(REJECTION_REASON_MAX_LENGTH)
  rejectionReason!: string;
}
