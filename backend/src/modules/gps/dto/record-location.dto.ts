import { IsNumber, IsOptional, IsString } from 'class-validator';

export class RecordLocationDto {
  @IsOptional()
  @IsString()
  riderId?: string;

  @IsNumber()
  lat!: number;

  @IsNumber()
  lng!: number;

  @IsOptional()
  @IsNumber()
  accuracy?: number;

  @IsOptional()
  @IsNumber()
  heading?: number;

  @IsOptional()
  @IsNumber()
  speed?: number;

  @IsOptional()
  @IsString()
  recordedAt?: string;
}
