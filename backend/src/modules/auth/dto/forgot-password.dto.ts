import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsEmail } from 'class-validator';
import { normalizeEmail } from '../../../common/utils/dto-transforms';

export class ForgotPasswordDto {
  @ApiProperty({ example: 'juan.delacruz@email.com' })
  @Transform(({ value }) => normalizeEmail(value))
  @IsEmail({}, { message: 'Enter a valid email address' })
  email!: string;
}
