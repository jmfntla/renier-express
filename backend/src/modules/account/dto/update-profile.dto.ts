import { ApiProperty } from '@nestjs/swagger';
import { IsString, MaxLength, MinLength } from 'class-validator';

export class UpdateProfileDto {
  @ApiProperty({ example: 'Juan dela Cruz' })
  @IsString()
  @MinLength(2)
  @MaxLength(100)
  fullName!: string;

  @ApiProperty({ example: '+63 917 123 4567' })
  @IsString()
  @MinLength(7)
  @MaxLength(20)
  contactNumber!: string;
}
