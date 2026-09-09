import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { Matches } from 'class-validator';
import { stripWhitespace } from '../../../common/utils/dto-transforms';

/**
 * The body of both email-proving endpoints: confirming the address on the
 * account, and confirming a change to a new one. Same shape, so one class.
 */
export class EmailCodeDto {
  @ApiProperty({ example: '048213', description: 'The 6-digit code we mailed' })
  @Transform(({ value }) => stripWhitespace(value))
  @Matches(/^\d{6}$/, { message: 'Enter the 6-digit code from your email' })
  code!: string;
}
