import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNumber, IsOptional, IsString } from 'class-validator';

export class CreatePickupProofDto {
  @ApiProperty({ example: 'stop-001-abc' })
  @IsString()
  stopId!: string;

  @ApiPropertyOptional({ example: 'pickup-photos/pickup-001.jpg' })
  @IsOptional()
  @IsString()
  photoPath?: string;

  @ApiPropertyOptional({
    example: 'https://storage.example.com/pickup-photos/pickup-001.jpg',
  })
  @IsOptional()
  @IsString()
  photoUrl?: string;

  @ApiPropertyOptional({ example: 'Collected from front desk.' })
  @IsOptional()
  @IsString()
  remarks?: string;

  @ApiPropertyOptional({ example: 14.5547 })
  @IsOptional()
  @IsNumber()
  latitude?: number;

  @ApiPropertyOptional({ example: 121.0244 })
  @IsOptional()
  @IsNumber()
  longitude?: number;
}
