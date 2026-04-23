import { IsEmail, IsOptional, IsString, MinLength } from 'class-validator';

export class RegisterDto {
  @IsEmail()
  email!: string;

  @IsString()
  @MinLength(6)
  password!: string;

  @IsString()
  fullName!: string;

  @IsString()
  contactNumber!: string;

  @IsOptional()
  @IsString()
  dcphIdPhotoPath?: string;

  @IsOptional()
  @IsString()
  dcphIdPhotoUrl?: string;
}
