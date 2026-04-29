import { IsNumber, IsOptional, IsString } from 'class-validator';

export class CreateIntradayDto {
  @IsString()
  recipientName!: string;

  @IsString()
  recipientContact!: string;

  @IsString()
  pickupAddress!: string;

  @IsNumber()
  pickupLatitude!: number;

  @IsNumber()
  pickupLongitude!: number;

  @IsString()
  dropoffAddress!: string;

  @IsNumber()
  dropoffLatitude!: number;

  @IsNumber()
  dropoffLongitude!: number;

  @IsString()
  itemDescription!: string;

  @IsOptional()
  @IsString()
  timeWindowPreference?: string;
}
