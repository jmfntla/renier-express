import { ApiProperty } from '@nestjs/swagger';
import { IsEmail, IsString } from 'class-validator';

export class ChangeEmailDto {
  @ApiProperty({ example: 'newemail@example.com' })
  @IsEmail()
  newEmail!: string;

  @ApiProperty({ description: 'Current password for verification' })
  @IsString()
  currentPassword!: string;
}
