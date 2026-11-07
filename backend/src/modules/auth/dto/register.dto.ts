import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsEmail,
  IsOptional,
  IsStrongPassword,
  IsString,
  Matches,
} from 'class-validator';

const fullNameRegex = /^[A-Za-z]+(?:[ '-][A-Za-z]+)*$/;
const philippineMobileNumberRegex = /^(?:\+63|0)9\d{9}$/;

function trimString(value: unknown, lowerCase = false): unknown {
  if (typeof value !== 'string') {
    return value;
  }

  const trimmed = value.trim();
  return lowerCase ? trimmed.toLowerCase() : trimmed;
}

function normalizePhilippineMobileNumber(value: unknown): unknown {
  if (typeof value !== 'string') {
    return value;
  }

  const condensed = value.trim().replace(/[\s-]/g, '');
  if (condensed.startsWith('+639')) {
    return `0${condensed.slice(3)}`;
  }

  return condensed;
}

export class RegisterDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  acceptedTermsVersion?: string;

  @ApiProperty({ example: 'juan.delacruz@email.com' })
  @Transform(({ value }) => trimString(value, true))
  @IsEmail({}, { message: 'Enter a valid email address' })
  email!: string;

  @ApiProperty({
    example: 'SecurePass123!',
    description:
      'Must be at least 8 characters and include uppercase, lowercase, number, and special character.',
  })
  @IsString()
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
  password!: string;

  @ApiProperty({ example: 'Juan Dela Cruz' })
  @Transform(({ value }) => trimString(value))
  @IsString()
  @Matches(fullNameRegex, {
    message:
      'Full name must contain letters only and may include spaces, apostrophes, or hyphens',
  })
  fullName!: string;

  @ApiProperty({
    example: '09171234567',
    description:
      'Philippine mobile number in 09XXXXXXXXX or +639XXXXXXXXX format.',
  })
  @Transform(({ value }) => normalizePhilippineMobileNumber(value))
  @IsString()
  @Matches(philippineMobileNumberRegex, {
    message: 'Enter a valid Philippine mobile number',
  })
  contactNumber!: string;

  @ApiPropertyOptional({ example: 'dcph-ids/abc123.jpg' })
  @IsOptional()
  @Transform(({ value }) => trimString(value))
  @IsString()
  dcphIdPhotoPath?: string;

  @ApiPropertyOptional({ example: 'https://storage.example.com/dcph-ids/abc123.jpg' })
  @IsOptional()
  @Transform(({ value }) => trimString(value))
  @IsString()
  dcphIdPhotoUrl?: string;

  @ApiPropertyOptional({
    example: 'Ab3dE6fGh1',
    description:
      'Optional fast-track invite code from admin. Must be 10 characters and include uppercase, lowercase, and numbers.',
  })
  @IsOptional()
  @Transform(({ value }) => trimString(value))
  @IsString()
  @Matches(/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)[A-Za-z\d]{10}$/, {
    message:
      'Invite code must be 10 characters and include uppercase, lowercase, and numbers',
  })
  inviteCode?: string;
}
