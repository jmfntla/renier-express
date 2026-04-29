import { IsOptional, IsString } from 'class-validator';

export class UploadSignatureDto {
  @IsOptional()
  @IsString()
  orderId?: string;

  @IsOptional()
  @IsString()
  stopId?: string;
}
