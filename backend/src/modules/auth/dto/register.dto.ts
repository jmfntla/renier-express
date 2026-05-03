import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsOptional, IsString, MinLength } from 'class-validator';

export class RegisterDto {
  @ApiProperty({ example: 'juan.delacruz@email.com' })
  @IsEmail()
  email!: string;

  @ApiProperty({ example: 'SecurePass123', minLength: 6 })
  @IsString()
  @MinLength(6)
  password!: string;

  @ApiProperty({ example: 'Juan Dela Cruz' })
  @IsString()
  fullName!: string;

  @ApiProperty({ example: '09171234567' })
  @IsString()
  contactNumber!: string;

  @ApiPropertyOptional({ example: 'dcph-ids/abc123.jpg' })
  @IsOptional()
  @IsString()
  dcphIdPhotoPath?: string;

  @ApiPropertyOptional({ example: 'https://storage.example.com/dcph-ids/abc123.jpg' })
  @IsOptional()
  @IsString()
  dcphIdPhotoUrl?: string;
}
