import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsEmail, IsStrongPassword, Matches } from 'class-validator';
import {
  normalizeEmail,
  stripWhitespace,
} from '../../../common/utils/dto-transforms';

export class ResetPasswordDto {
  @ApiProperty({ example: 'juan.delacruz@email.com' })
  @Transform(({ value }) => normalizeEmail(value))
  @IsEmail({}, { message: 'Enter a valid email address' })
  email!: string;

  @ApiProperty({ example: '048213', description: 'The 6-digit code we mailed' })
  @Transform(({ value }) => stripWhitespace(value))
  @Matches(/^\d{6}$/, { message: 'Enter the 6-digit code from your email' })
  code!: string;

  @ApiProperty({
    example: 'SecurePass123!',
    description:
      'Must be at least 8 characters and include uppercase, lowercase, number, and special character.',
  })
  // Matches RegisterDto rather than the older MinLength(6) used by
  // change-password: a reset that accepts a weaker password than registration
  // would be a way to downgrade an account's password rules.
  @IsStrongPassword(
    {
      minLength: 8,
      minLowercase: 1,
      minUppercase: 1,
      minNumbers: 1,
      minSymbols: 1,
    },
    {
      message:
        'Password must be at least 8 characters and include uppercase, lowercase, number, and special character',
    },
  )
  newPassword!: string;
}
