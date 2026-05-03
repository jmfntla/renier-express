import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  Min,
} from 'class-validator';

export class AddressDto {
  @ApiProperty({ example: 'Home' })
  @IsString()
  label!: string;

  @ApiProperty({ example: '123 Rizal Ave, Brgy. San Antonio, Makati City' })
  @IsString()
  formattedAddress!: string;

  @ApiProperty({ example: 14.5547, minimum: -90, maximum: 90 })
  @IsNumber()
  @Min(-90)
  @Max(90)
  latitude!: number;

  @ApiProperty({ example: 121.0244, minimum: -180, maximum: 180 })
  @IsNumber()
  @Min(-180)
  @Max(180)
  longitude!: number;

  @ApiPropertyOptional({ example: 'ChIJk0-09JnJlzMRwBkzfg0mJQA' })
  @IsOptional()
  @IsString()
  placeId?: string;

  @ApiPropertyOptional({ example: 'Gate code: 1234, leave at guard house' })
  @IsOptional()
  @IsString()
  notes?: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @IsBoolean()
  isDefault?: boolean;
}
