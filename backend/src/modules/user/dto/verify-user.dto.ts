import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsOptional, IsString } from 'class-validator';

export class VerifyUserDto {
  @ApiPropertyOptional({ example: 'Invalid DCPH ID photo — blurry image' })
  @IsOptional()
  @IsString()
  rejectionReason?: string;
}
