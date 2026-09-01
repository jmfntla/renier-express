import { ApiProperty } from '@nestjs/swagger';
import { IsString, MinLength } from 'class-validator';

export class ResetMemberPasswordDto {
  @ApiProperty({
    description: 'New password to set for the member (min 6 characters)',
    minLength: 6,
  })
  @IsString()
  @MinLength(6)
  newPassword!: string;
}
