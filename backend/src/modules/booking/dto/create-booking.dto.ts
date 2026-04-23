import {
  IsDateString,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';

export class CreateBookingDto {
  @IsString()
  pickupAddress!: string;

  @IsNumber()
  pickupLat!: number;

  @IsNumber()
  pickupLng!: number;

  @IsString()
  dropoffAddress!: string;

  @IsNumber()
  dropoffLat!: number;

  @IsNumber()
  dropoffLng!: number;

  @IsString()
  recipientName!: string;

  @IsString()
  recipientContact!: string;

  @IsOptional()
  @IsUUID()
  recipientId?: string;

  @IsDateString()
  preferredPickupDate!: string;

  @IsDateString()
  preferredDeliveryDate!: string;

  @IsOptional()
  @IsIn(['morning', 'afternoon', 'evening'])
  timeWindowPreference?: 'morning' | 'afternoon' | 'evening';

  @IsString()
  itemDescription!: string;

  @IsOptional()
  @IsString()
  itemPhotoPath?: string;

  @IsOptional()
  @IsString()
  itemPhotoUrl?: string;
}
