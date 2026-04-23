import { IsOptional, IsString } from 'class-validator';

export class VerifyUserDto {
  @IsOptional()
  @IsString()
  rejectionReason?: string;
}
