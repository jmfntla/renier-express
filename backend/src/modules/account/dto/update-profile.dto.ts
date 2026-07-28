import { ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsOptional,
  IsString,
  MaxLength,
  MinLength,
} from 'class-validator';

export class UpdateProfileDto {
  @ApiPropertyOptional({ example: 'Juan dela Cruz' })
  @IsOptional()
  @IsString()
  @MinLength(2)
  @MaxLength(100)
  fullName?: string;

  @ApiPropertyOptional({ example: '+63 917 123 4567' })
  @IsOptional()
  @IsString()
  @MinLength(7)
  @MaxLength(20)
  contactNumber?: string;

  @ApiPropertyOptional({ example: 'avatars/1718870400000.jpg' })
  @IsOptional()
  @IsString()
  @MaxLength(300)
  avatarPath?: string;
}
