import { IsNumber, IsOptional, IsString } from 'class-validator';
import { PaymentStatus } from '../../../store/types';

export class CreatePodDto {
  @IsString()
  stopId!: string;

  @IsString()
  photoUrl!: string;

  @IsString()
  signatureUrl!: string;

  @IsOptional()
  @IsString()
  remarks?: string;

  paymentStatus!: PaymentStatus;

  @IsOptional()
  @IsNumber()
  latitude?: number;

  @IsOptional()
  @IsNumber()
  longitude?: number;
}
