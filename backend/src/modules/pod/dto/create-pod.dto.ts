import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsNumber, IsOptional, IsString } from 'class-validator';

export class CreatePodDto {
  @ApiProperty({ example: 'stop-001-abc' })
  @IsString()
  stopId!: string;

  @ApiPropertyOptional({ example: 'pod-photos/delivery-001.jpg' })
  @IsOptional()
  @IsString()
  photoPath?: string;

  @ApiPropertyOptional({ example: 'pod-photos/signature-001.png' })
  @IsOptional()
  @IsString()
  signaturePath?: string;

  @ApiPropertyOptional({
    example: 'https://storage.example.com/pod-photos/delivery-001.jpg',
  })
  @IsOptional()
  @IsString()
  photoUrl?: string;

  @ApiPropertyOptional({
    example: 'https://storage.example.com/pod-photos/signature-001.png',
  })
  @IsOptional()
  @IsString()
  signatureUrl?: string;

  @ApiPropertyOptional({ example: 'Received by security guard at lobby' })
  @IsOptional()
  @IsString()
  remarks?: string;

  @ApiProperty({ example: 'paid', enum: ['paid', 'unpaid'] })
  @IsIn(['paid', 'unpaid'])
  paymentStatus!: 'paid' | 'unpaid';

  @ApiPropertyOptional({
    example: 1620,
    description:
      'Actual amount collected from the recipient at handoff. Used for COD reconciliation.',
  })
  @IsOptional()
  @IsNumber()
  amountCollected?: number;

  @ApiPropertyOptional({
    example: 'Recipient short on cash, balance to be settled by the sender',
    description:
      'Required when amountCollected is below the order total. Recorded on the POD so short payments are reviewable rather than silent.',
  })
  @IsOptional()
  @IsString()
  collectionShortfallReason?: string;

  @ApiPropertyOptional({ example: 14.5547 })
  @IsOptional()
  @IsNumber()
  latitude?: number;

  @ApiPropertyOptional({ example: 121.0244 })
  @IsOptional()
  @IsNumber()
  longitude?: number;
}
