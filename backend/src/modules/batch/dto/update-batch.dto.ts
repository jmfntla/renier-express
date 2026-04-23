import { IsBoolean, IsOptional, IsString } from 'class-validator';

export class UpdateBatchDto {
  @IsOptional()
  @IsString()
  assignedRiderId?: string;

  @IsOptional()
  @IsBoolean()
  isConfirmed?: boolean;
}
