import { IsIn, IsNumber, IsOptional, IsString } from 'class-validator';

export class CreatePodDto {
  @IsString()
  stopId!: string;

  @IsOptional()
  @IsString()
  photoPath?: string;

  @IsOptional()
  @IsString()
  signaturePath?: string;

  @IsOptional()
  @IsString()
  photoUrl?: string;

  @IsOptional()
  @IsString()
  signatureUrl?: string;

  @IsOptional()
  @IsString()
  remarks?: string;

  @IsIn(['paid', 'unpaid'])
  paymentStatus!: 'paid' | 'unpaid';

  @IsOptional()
  @IsNumber()
  latitude?: number;

  @IsOptional()
  @IsNumber()
  longitude?: number;
}
